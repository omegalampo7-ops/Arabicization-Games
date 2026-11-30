package com.omega.arabify

import java.io.File
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.util.zip.ZipEntry
import java.util.zip.ZipOutputStream
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class Il2CppRefusalMessageTest {

    private fun minimalMetadata(): ByteArray {
        val literal = "Start Game".toByteArray(Charsets.US_ASCII)
        val tableOffset = 24
        val dataOffset = tableOffset + 8
        val buffer = ByteBuffer.allocate(dataOffset + literal.size).order(ByteOrder.LITTLE_ENDIAN)
        buffer.putInt(0, Il2CppGlobalMetadata.MAGIC.toInt())
        buffer.putInt(4, 29)
        buffer.putInt(8, tableOffset)
        buffer.putInt(12, 1)
        buffer.putInt(16, dataOffset)
        buffer.putInt(20, literal.size)
        buffer.putInt(tableOffset, literal.size)
        buffer.putInt(tableOffset + 4, 0)
        System.arraycopy(literal, 0, buffer.array(), dataOffset, literal.size)
        return buffer.array()
    }

    private fun apkWithMetadata(withMetadata: Boolean): File {
        val apk = File.createTempFile("il2cpp-refusal", ".apk")
        apk.deleteOnExit()
        ZipOutputStream(apk.outputStream()).use { zip ->
            if (withMetadata) {
                zip.putNextEntry(ZipEntry("assets/bin/Data/Managed/Metadata/global-metadata.dat"))
                zip.write(minimalMetadata())
                zip.closeEntry()
            }
        }
        return apk
    }

    @Test
    fun `refusal includes the read-only literal inventory when metadata parses`() {
        val message = il2cppRefusalMessage(apkWithMetadata(withMetadata = true))
        assertTrue(message.contains("1"))
        assertTrue(message.length > "هذه اللعبة تستخدم Unity IL2CPP".length)
    }

    @Test
    fun `refusal stays plain when the metadata entry is absent`() {
        val message = il2cppRefusalMessage(apkWithMetadata(withMetadata = false))
        assertFalse(message.contains("جدول النصوص"))
    }
}
