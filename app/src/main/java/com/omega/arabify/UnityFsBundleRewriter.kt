package com.omega.arabify

import java.io.ByteArrayOutputStream
import java.io.File
import java.io.RandomAccessFile
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.nio.file.Files
import java.nio.file.StandardCopyOption
import java.security.MessageDigest

internal data class UnityFsRewriteReport(
    val nodePath: String,
    val oldNodeBytes: Long,
    val newNodeBytes: Long,
    val deltaBytes: Long,
    val shiftedNodeCount: Int,
    val blockCount: Int,
    val newFileBytes: Long
)

/**
 * Bounded, file-backed UnityFS writer: replaces exactly one directory node
 * (for example a patched SerializedFile) inside a UnityFS bundle and rebuilds
 * the container.
 *
 * Safety properties:
 * - The decompressed block stream is rebuilt with only the target node's byte
 *   range changed; every other node's bytes are re-compared after writing.
 * - Storage blocks are re-chunked and compressed with the same LZ4 block format
 *   the decoder reads (raw lz4-java blocks); blocks that do not compress are
 *   stored uncompressed, which Unity accepts.
 * - The block info keeps its original codec: NONE and LZ4 pass through, and
 *   LZMA block info is recompressed as Unity's raw LZMA1 layout (verified
 *   through the strict decoder round-trip).
 * - The rebuilt bundle is written to a sibling temporary file, decoded and
 *   byte-verified there, then atomically published. A failed write/verification
 *   never deletes or truncates an existing destination.
 *
 * Memory profile: decoded streams, the rebuilt stream and the compressed data
 * region all live in temporary files next to the output, so heap use stays at
 * one compression chunk (a few MiB) plus the directory tables, whatever the
 * bundle size. The guardrail moved from a heap-derived stream cap to a free
 * disk-space gate (about 4x the input size) plus the caller's hard decoded
 * ceiling; per-block and directory-table limits stay heap-derived.
 *
 * The 16-byte block-info hash slot is written as truncated SHA-256 of the
 * decompressed stream. Unity uses this field as a cache hint; neither the
 * engine loader nor our own parser validates it, and no engine-side
 * integrity check depends on it.
 */
internal object UnityFsBundleRewriter {
    private const val BLOCK_CHUNK_BYTES = 4 * 1024 * 1024
    private const val COPY_BUFFER_BYTES = 1024 * 1024
    private const val MAX_NODE_BYTES = 256L * 1024L * 1024L
    /** original stream + rebuilt stream + data region + output temp. */
    private const val DISK_SPACE_MULTIPLIER = 4L

    fun rewriteNode(
        input: File,
        output: File,
        nodePath: String,
        replacement: ByteArray,
        limits: UnityFsDecodeLimits = UnityFsDecodeLimits(),
        maxHeapBytes: Long = Runtime.getRuntime().maxMemory(),
        availableDiskBytes: Long? = null
    ): UnityFsRewriteReport {
        require(input.isFile) { "ملف UnityFS الأصلي غير موجود." }
        require(input.canonicalFile != output.canonicalFile) {
            "لا يمكن الكتابة فوق حزمة UnityFS الأصلية نفسها، حتى عبر مسار بديل."
        }
        require(replacement.isNotEmpty()) { "بيانات العقدة البديلة فارغة." }
        require(replacement.size.toLong() <= MAX_NODE_BYTES) { "بيانات العقدة البديلة تتجاوز الحد الآمن." }
        require(nodePath.isNotBlank() && nodePath.length <= 4096 && nodePath.none { it.isISOControl() }) {
            "مسار العقدة داخل الحزمة غير صالح."
        }

        val rewriteLimits = UnityFsRewriteMemoryBudget.constrain(limits, maxHeapBytes)

        val outputParent = output.absoluteFile.parentFile
            ?: error("مجلد الملف الناتج غير صالح.")
        require(outputParent.isDirectory || outputParent.mkdirs()) {
            "تعذر تجهيز مجلد الملف الناتج."
        }
        val freeDiskBytes = availableDiskBytes ?: outputParent.usableSpace
        val requiredDiskBytes = Math.multiplyExact(input.length(), DISK_SPACE_MULTIPLIER)
        require(freeDiskBytes >= requiredDiskBytes) {
            "مساحة التخزين المتاحة غير كافية لإعادة بناء الحزمة بأمان."
        }

        val workDir = Files.createTempDirectory(outputParent.toPath(), ".arabify-unityfs-").toFile()
        var temporaryOutput: File? = null
        try {
            // Parse header and block info exactly like the decoder does, and
            // stream the decoded blocks into a temp file (never the heap).
            val (header, rawHeader) = readBundleHeader(input)
            val blockInfo: UnityBlockInfo
            val originalStream = File(workDir, "original.stream")
            originalStream.outputStream().buffered().use { streamOut ->
                val result = UnityFsBundleDecoder.decode(input, streamOut, rewriteLimits)
                    ?: error("تعذر فك ترميز حزمة UnityFS الأصلية؛ لن نعيد بناء ما لا نستطيع قراءته.")
                blockInfo = result.blockInfo
            }
            val originalStreamSize = originalStream.length()

            val target = blockInfo.nodes.singleOrNull { it.path == nodePath }
                ?: error("لم يتم العثور على العقدة المطلوبة داخل الحزمة: $nodePath")
            val delta = replacement.size.toLong() - target.size
            val newStreamSize = Math.addExact(originalStreamSize, delta)
            require(newStreamSize in 1L..rewriteLimits.maxTotalDecodedBytes) {
                "حجم البيانات المفكوكة بعد إعادة البناء يتجاوز الحد الآمن."
            }

            // Rebuild the decompressed stream as a file with only the target
            // range replaced.
            val newStream = File(workDir, "new.stream")
            newStream.outputStream().buffered().use { streamOut ->
                copyFileRange(originalStream, 0L, target.offset, streamOut)
                streamOut.write(replacement)
                copyFileRange(
                    originalStream, target.offset + target.size,
                    originalStreamSize - (target.offset + target.size), streamOut
                )
            }
            require(newStream.length() == newStreamSize) { "حجم التدفق المعاد بناؤه غير متوقع." }

            // New directory: shift every node after the target by the delta.
            val newNodes = blockInfo.nodes.map { node ->
                when {
                    node.path == nodePath -> node.copy(size = replacement.size.toLong())
                    node.offset > target.offset -> node.copy(offset = node.offset + delta)
                    else -> node
                }
            }
            require(UnityBundleNodeSafety.validateNodeLayout(newNodes, newStreamSize)) {
                "تخطيط العقد الجديد داخل الحزمة غير آمن."
            }

            // Re-chunk and compress storage blocks into a temp data file,
            // keeping only the small block table in heap.
            val lz4Factory = net.jpountz.lz4.LZ4Factory.fastestInstance()
            val compressor = lz4Factory.fastCompressor()
            val newBlocks = mutableListOf<UnityStorageBlock>()
            val dataRegion = File(workDir, "blocks.data")
            RandomAccessFile(newStream, "r").use { streamIn ->
                dataRegion.outputStream().buffered().use { dataOut ->
                    var cursor = 0L
                    while (cursor < newStreamSize) {
                        val chunkSize = minOf(BLOCK_CHUNK_BYTES.toLong(), newStreamSize - cursor).toInt()
                        val chunk = ByteArray(chunkSize)
                        streamIn.seek(cursor)
                        streamIn.readFully(chunk)
                        val maxCompressed = compressor.maxCompressedLength(chunkSize)
                        val compressed = ByteArray(maxCompressed)
                        val written = compressor.compress(chunk, 0, chunkSize, compressed, 0, maxCompressed)
                        if (written >= chunkSize) {
                            newBlocks += UnityStorageBlock(chunkSize.toLong(), chunkSize.toLong(), 0)
                            dataOut.write(chunk)
                        } else {
                            newBlocks += UnityStorageBlock(chunkSize.toLong(), written.toLong(), 2)
                            dataOut.write(compressed, 0, written)
                        }
                        cursor += chunkSize
                    }
                }
            }

            // Rebuild the block-info buffer (big-endian, same layout the parser
            // reads). The 16-byte hash slot is a Unity cache hint: the engine
            // loader does not validate it and neither does our strict parser.
            // SHA-256 truncated to the field width keeps it deterministic.
            val hash = sha256OfFile(newStream).copyOf(16)
            val infoBytes = buildBlockInfo(hash, newBlocks, newNodes)
            require(infoBytes.size.toLong() <= rewriteLimits.maxBlockInfoBytes) {
                "جدول فهرس الحزمة المعاد بناؤه يتجاوز الحد الآمن."
            }

            // Compress the block info with the original codec where we support
            // writing it.
            val infoCodec = unityCompressionCodecFromFlags(header.flags)
                ?: error("ترميز بيانات الحزمة غير مدعوم.")
            val compressedInfo = when (infoCodec) {
                UnityCompressionCodec.NONE -> infoBytes
                UnityCompressionCodec.LZ4_BLOCK -> {
                    val max = compressor.maxCompressedLength(infoBytes.size)
                    val buffer = ByteArray(max)
                    val written = compressor.compress(infoBytes, 0, infoBytes.size, buffer, 0, max)
                    buffer.copyOf(written)
                }
                UnityCompressionCodec.LZMA_ALONE ->
                    lzmaCompressUnityBlockInfo(infoBytes, rewriteLimits.maxLzmaMemoryBytes)
            }

            // File layout (block info at start or at end), computed before
            // writing so the declared size is known up front.
            val alignedHeaderEnd = if (UnityFsBundleDecoder.unityFsNeedsHeaderAlignment(header)) {
                UnityFsBundleDecoder.unityFsAlign16(header.headerSize.toLong())
            } else {
                header.headerSize.toLong()
            }
            val padDataStart = (header.flags and UnityFsBundleDecoder.FLAG_BLOCK_INFO_NEEDS_PADDING_AT_START) != 0L
            fun pad16(position: Long): Long = (16L - (position % 16L)) % 16L
            val dataLength = dataRegion.length()
            val declaredSize: Long
            val infoFirst = !header.blocksInfoAtEnd
            if (infoFirst) {
                val afterInfo = alignedHeaderEnd + compressedInfo.size
                declaredSize = afterInfo + (if (padDataStart) pad16(afterInfo) else 0L) + dataLength
            } else {
                val dataStart = alignedHeaderEnd + (if (padDataStart) pad16(alignedHeaderEnd) else 0L)
                declaredSize = dataStart + dataLength + compressedInfo.size
            }

            // Patch declaredSize / info sizes into the header copy (last 20
            // bytes) before writing it once.
            val patchedHeader = rawHeader.copyOf()
            val headerBuffer = ByteBuffer.wrap(patchedHeader).order(ByteOrder.BIG_ENDIAN)
            headerBuffer.putLong(header.headerSize - 20, declaredSize)
            headerBuffer.putInt(header.headerSize - 12, compressedInfo.size)
            headerBuffer.putInt(header.headerSize - 8, infoBytes.size)

            temporaryOutput = Files.createTempFile(
                outputParent.toPath(), ".arabify-unityfs-", ".tmp"
            ).toFile()
            temporaryOutput.outputStream().buffered().use { fileOut ->
                fileOut.write(patchedHeader)
                repeat((alignedHeaderEnd - header.headerSize).toInt()) { fileOut.write(0) }
                if (infoFirst) {
                    fileOut.write(compressedInfo)
                    if (padDataStart) {
                        val position = alignedHeaderEnd + compressedInfo.size
                        repeat(pad16(position).toInt()) { fileOut.write(0) }
                    }
                    copyFileRange(dataRegion, 0L, dataLength, fileOut)
                } else {
                    if (padDataStart) {
                        repeat(pad16(alignedHeaderEnd).toInt()) { fileOut.write(0) }
                    }
                    copyFileRange(dataRegion, 0L, dataLength, fileOut)
                    fileOut.write(compressedInfo)
                }
            }
            require(temporaryOutput.length() == declaredSize) {
                "حجم الحزمة المعاد بناؤها لا يطابق الحجم المعلن."
            }

            val report = UnityFsRewriteReport(
                nodePath = nodePath,
                oldNodeBytes = target.size,
                newNodeBytes = replacement.size.toLong(),
                deltaBytes = delta,
                shiftedNodeCount = blockInfo.nodes.count { it.offset > target.offset },
                blockCount = newBlocks.size,
                newFileBytes = declaredSize
            )
            verifyRewrittenBundle(
                temporaryOutput, rewriteLimits, blockInfo, originalStream,
                nodePath, replacement, newStream, workDir
            )
            Files.move(
                temporaryOutput.toPath(),
                output.absoluteFile.toPath(),
                StandardCopyOption.ATOMIC_MOVE,
                StandardCopyOption.REPLACE_EXISTING
            )
            temporaryOutput = null
            return report
        } finally {
            temporaryOutput?.delete()
            workDir.deleteRecursively()
        }
    }

    /**
     * Compresses block info the way Unity writes it: a raw LZMA1 stream
     * prefixed with only the 5-byte properties/dictionary header. XZ for Java
     * emits the LZMA-alone container (which adds an 8-byte uncompressed-size
     * field after the properties), so the size field is stripped back out;
     * the block metadata already carries the size. The preset is the highest
     * whose encoder fits the LZMA memory budget. Output round-trips through
     * the same strict decoder path that reads Unity-produced bundles.
     */
    private fun lzmaCompressUnityBlockInfo(data: ByteArray, memoryBudgetBytes: Long): ByteArray {
        var options: org.tukaani.xz.LZMA2Options? = null
        for (preset in 9 downTo 0) {
            val candidate = org.tukaani.xz.LZMA2Options(preset)
            val encoderBytes = 2L * candidate.dictSize + 2L * 1024L * 1024L
            if (encoderBytes <= memoryBudgetBytes) {
                options = candidate
                break
            }
        }
        requireNotNull(options) { "ميزانية الذاكرة لا تسمح بضغط فهرس الحزمة بترميز LZMA بأمان." }
        val alone = ByteArrayOutputStream()
        val lzmaOut = org.tukaani.xz.LZMAOutputStream(alone, options, data.size.toLong())
        lzmaOut.write(data)
        lzmaOut.finish()
        val bytes = alone.toByteArray()
        require(bytes.size >= 13) { "ناتج ترميز LZMA أقصر من ترويسته." }
        val stripped = ByteArray(bytes.size - 8)
        System.arraycopy(bytes, 0, stripped, 0, 5)
        System.arraycopy(bytes, 13, stripped, 5, bytes.size - 13)
        return stripped
    }

    private fun readBundleHeader(input: File): Pair<UnityArchiveHeader, ByteArray> {
        val prefix = ByteArray(minOf(input.length(), 1024L).toInt())
        RandomAccessFile(input, "r").use { it.seek(0L); it.readFully(prefix) }
        val header = UnityArchiveHeaderParser.parse(prefix, input.length())
            ?: error("ترويسة UnityFS غير صالحة.")
        require(header.signature == "UnityFS") { "إعادة البناء مدعومة لحزم UnityFS فقط." }
        return header to prefix.copyOf(header.headerSize)
    }

    private fun buildBlockInfo(
        hash: ByteArray,
        blocks: List<UnityStorageBlock>,
        nodes: List<UnityBundleNode>
    ): ByteArray {
        val infoRaw = ByteArrayOutputStream()
        fun be32(value: Long) {
            require(value in 1..0xffffffffL)
            infoRaw.write(ByteBuffer.allocate(4).order(ByteOrder.BIG_ENDIAN).putInt(value.toInt()).array())
        }
        infoRaw.write(hash)
        be32(blocks.size.toLong())
        blocks.forEach { block ->
            be32(block.uncompressedSize)
            be32(block.compressedSize)
            infoRaw.write(ByteBuffer.allocate(2).order(ByteOrder.BIG_ENDIAN).putShort(block.flags.toShort()).array())
        }
        be32(nodes.size.toLong())
        nodes.forEach { node ->
            infoRaw.write(ByteBuffer.allocate(8).order(ByteOrder.BIG_ENDIAN).putLong(node.offset).array())
            infoRaw.write(ByteBuffer.allocate(8).order(ByteOrder.BIG_ENDIAN).putLong(node.size).array())
            infoRaw.write(ByteBuffer.allocate(4).order(ByteOrder.BIG_ENDIAN).putInt(node.flags.toInt()).array())
            infoRaw.write(node.path.toByteArray(Charsets.UTF_8))
            infoRaw.write(0)
        }
        return infoRaw.toByteArray()
    }

    private fun sha256OfFile(file: File): ByteArray {
        val digest = MessageDigest.getInstance("SHA-256")
        file.inputStream().buffered().use { input ->
            val buffer = ByteArray(COPY_BUFFER_BYTES)
            while (true) {
                val read = input.read(buffer)
                if (read < 0) break
                digest.update(buffer, 0, read)
            }
        }
        return digest.digest()
    }

    private fun copyFileRange(source: File, offset: Long, length: Long, out: java.io.OutputStream) {
        if (length == 0L) return
        require(offset >= 0L && length > 0L && offset <= source.length() - length) {
            "نطاق النسخ خارج حدود ملف التدفق."
        }
        RandomAccessFile(source, "r").use { input ->
            input.seek(offset)
            val buffer = ByteArray(minOf(COPY_BUFFER_BYTES.toLong(), length).toInt())
            var remaining = length
            while (remaining > 0L) {
                val read = input.read(buffer, 0, minOf(buffer.size.toLong(), remaining).toInt())
                if (read < 0) error("نهاية ملف التدفق قبل اكتمال النسخ.")
                out.write(buffer, 0, read)
                remaining -= read
            }
        }
    }

    private fun verifyRewrittenBundle(
        output: File,
        limits: UnityFsDecodeLimits,
        originalInfo: UnityBlockInfo,
        originalStream: File,
        nodePath: String,
        replacement: ByteArray,
        expectedStream: File,
        workDir: File
    ) {
        val actualStream = File(workDir, "verify.stream")
        val decoded = actualStream.outputStream().buffered().use { streamOut ->
            UnityFsBundleDecoder.decode(output, streamOut, limits)
        } ?: error("فشل التحقق: الحزمة الناتجة لا تُفك بفكّاك UnityFS.")
        require(actualStream.length() == expectedStream.length()) {
            "فشل التحقق: حجم البيانات المفكوكة من الحزمة الناتجة لا يطابق المتوقع."
        }
        require(fileContentsEqual(actualStream, expectedStream)) {
            "فشل التحقق: البيانات المفكوكة من الحزمة الناتجة لا تطابق المتوقع."
        }
        require(decoded.blockInfo.nodes.size == originalInfo.nodes.size) {
            "فشل التحقق: عدد العقد تغيّر."
        }
        require(UnityBundleNodeSafety.validateNodeLayout(decoded.blockInfo.nodes, actualStream.length())) {
            "فشل التحقق: تخطيط العقد الناتج غير آمن."
        }
        // Index once: repeatedly calling single { path == ... } for every original
        // node made verification quadratic on bundles with large directory tables.
        val newNodesByPath = HashMap<String, UnityBundleNode>(decoded.blockInfo.nodes.size)
        decoded.blockInfo.nodes.forEach { node ->
            require(newNodesByPath.put(node.path, node) == null) {
                "فشل التحقق: مسار عقدة مكرر في الحزمة الناتجة."
            }
        }
        require(newNodesByPath.size == originalInfo.nodes.size) {
            "فشل التحقق: عدد مسارات العقد الناتجة لا يطابق الأصل."
        }

        val target = newNodesByPath[nodePath]
            ?: error("فشل التحقق: العقدة الهدف غابت من الحزمة الناتجة.")
        require(target.size == replacement.size.toLong()) {
            "فشل التحقق: حجم العقدة الهدف غير صحيح."
        }
        require(fileRangeEqualsArray(actualStream, target.offset, replacement)) {
            "فشل التحقق: محتوى العقدة الهدف لا يطابق البيانات البديلة."
        }
        originalInfo.nodes.forEach { oldNode ->
            if (oldNode.path == nodePath) return@forEach
            val newNode = newNodesByPath[oldNode.path]
                ?: error("فشل التحقق: عقدة أصلية غابت من الحزمة الناتجة (" + oldNode.path + ").")
            require(newNode.size == oldNode.size) { "فشل التحقق: حجم عقدة غير مستهدفة تغيّر." }
            require(
                fileRangesEqual(
                    originalStream, oldNode.offset, actualStream, newNode.offset, oldNode.size
                )
            ) { "فشل التحقق: محتوى عقدة غير مستهدفة تغيّر (" + oldNode.path + ")." }
        }
        actualStream.delete()
    }

    /** Chunked whole-file comparison; no per-node slices, no heap copies. */
    private fun fileContentsEqual(left: File, right: File): Boolean {
        if (left.length() != right.length()) return false
        left.inputStream().buffered().use { leftIn ->
            right.inputStream().buffered().use { rightIn ->
                val leftBuffer = ByteArray(COPY_BUFFER_BYTES)
                val rightBuffer = ByteArray(COPY_BUFFER_BYTES)
                while (true) {
                    val leftRead = leftIn.read(leftBuffer)
                    val rightRead = rightIn.read(rightBuffer)
                    if (leftRead != rightRead) return false
                    if (leftRead < 0) return true
                    if (!leftBuffer.copyOf(leftRead).contentEquals(rightBuffer.copyOf(rightRead))) return false
                }
            }
        }
    }

    /** Compares a file range against an in-memory array, chunked. */
    private fun fileRangeEqualsArray(file: File, offset: Long, expected: ByteArray): Boolean {
        if (offset < 0L || offset > file.length() - expected.size) return false
        RandomAccessFile(file, "r").use { input ->
            input.seek(offset)
            val buffer = ByteArray(minOf(COPY_BUFFER_BYTES, expected.size))
            var position = 0
            while (position < expected.size) {
                val read = input.read(buffer, 0, minOf(buffer.size, expected.size - position))
                if (read < 0) return false
                for (index in 0 until read) {
                    if (buffer[index] != expected[position + index]) return false
                }
                position += read
            }
        }
        return true
    }

    /** Compares two validated file ranges, chunked. */
    private fun fileRangesEqual(
        left: File,
        leftOffset: Long,
        right: File,
        rightOffset: Long,
        length: Long
    ): Boolean {
        if (leftOffset < 0L || rightOffset < 0L || length < 0L) return false
        if (length > left.length() || length > right.length()) return false
        if (leftOffset > left.length() - length || rightOffset > right.length() - length) return false
        if (length == 0L) return true
        RandomAccessFile(left, "r").use { leftIn ->
            RandomAccessFile(right, "r").use { rightIn ->
                leftIn.seek(leftOffset)
                rightIn.seek(rightOffset)
                val leftBuffer = ByteArray(minOf(COPY_BUFFER_BYTES.toLong(), length).toInt())
                val rightBuffer = ByteArray(leftBuffer.size)
                var remaining = length
                while (remaining > 0L) {
                    val want = minOf(leftBuffer.size.toLong(), remaining).toInt()
                    val leftRead = leftIn.read(leftBuffer, 0, want)
                    val rightRead = rightIn.read(rightBuffer, 0, want)
                    if (leftRead != rightRead || leftRead < 0) return false
                    for (index in 0 until leftRead) {
                        if (leftBuffer[index] != rightBuffer[index]) return false
                    }
                    remaining -= leftRead
                }
            }
        }
        return true
    }
}
