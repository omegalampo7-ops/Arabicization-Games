package com.omega.arabify

import com.reandroid.apk.ApkModule
import com.reandroid.arsc.value.ValueType
import java.io.File
import java.util.Locale

/**
 * Reads and validates the identity graph of a base APK plus its split members.
 *
 * PackageManager.getPackageArchiveInfo is a base-APK parser. It cannot be used
 * as the only gate for a split set, so this reader opens each ZIP through
 * ARSCLib's file-backed ArchiveFile and parses only its binary manifest.
 */
internal data class ApkSplitSetIdentity(
    val packageName: String,
    val longVersionCode: Long,
    val splitName: String?,
    val isFeatureSplit: Boolean,
    val usesSplitName: String?,
    val configForSplit: String?
)

internal object ApkSplitSetMetadata {

    private const val MAX_MEMBERS = 64

    fun read(apk: File): ApkSplitSetIdentity {
        require(apk.isFile) { "ملف APK غير موجود: ${apk.name}" }
        val module = try {
            ApkModule.loadApkFile(apk)
        } catch (error: Exception) {
            throw IllegalArgumentException("تعذر فتح APK لقراءة AndroidManifest: ${apk.name}", error)
        }

        return module.use { opened ->
            val manifest = opened.getAndroidManifest()
                ?: throw IllegalArgumentException("ملف APK لا يحتوي AndroidManifest صالحًا: ${apk.name}")
            val root = manifest.getDocumentElement()
            require(root.getName() == "manifest") {
                "عنصر AndroidManifest الجذر غير صالح: ${apk.name}"
            }

            val packageName = manifest.getPackageName()?.takeIf { it.isNotBlank() }
                ?: throw IllegalArgumentException("اسم الحزمة مفقود داخل ${apk.name}")
            val versionCode = manifest.getVersionCode()
                ?: throw IllegalArgumentException("versionCode مفقود داخل ${apk.name}")
            require(versionCode >= 0) { "versionCode سالب داخل ${apk.name}" }

            // Android longVersionCode = (versionCodeMajor << 32) | versionCode.
            // ARSCLib 1.4 exposes the ordinary versionCode; read the optional
            // major attribute directly so split members cannot differ silently.
            val majorAttribute = root.searchAttributeByName("versionCodeMajor")
            val majorCode = when (majorAttribute?.getValueType()) {
                null -> 0L
                ValueType.DEC, ValueType.HEX -> majorAttribute.getData().toLong()
                else -> throw IllegalArgumentException("versionCodeMajor ليس عددًا صحيحًا داخل ${apk.name}")
            }
            require(majorCode in 0..Int.MAX_VALUE.toLong()) {
                "versionCodeMajor خارج النطاق المدعوم داخل ${apk.name}"
            }
            val longVersionCode = (majorCode shl 32) or (versionCode.toLong() and 0xffff_ffffL)

            val splitName = if (manifest.isSplit()) {
                manifest.getSplit()?.takeIf { it.isNotBlank() }
                    ?: throw IllegalArgumentException("ملف Split بلا اسم split صالح: ${apk.name}")
            } else {
                null
            }

            val featureAttribute = root.searchAttributeByName("isFeatureSplit")
            val isFeatureSplit = when (featureAttribute?.getValueType()) {
                null -> false
                ValueType.BOOLEAN -> featureAttribute.getValueAsBoolean()
                else -> throw IllegalArgumentException("isFeatureSplit ليس قيمة Boolean داخل ${apk.name}")
            }

            val configForSplit = readOptionalStringAttribute(root, "configForSplit", apk.name)
            val usesSplitElements = root.getElements("uses-split")
            val usesSplitNames = mutableListOf<String>()
            while (usesSplitElements.hasNext()) {
                val element = usesSplitElements.next()
                val dependency = element.searchAttributeByName("name")
                    ?: throw IllegalArgumentException("وسم uses-split بلا android:name داخل ${apk.name}")
                require(dependency.getValueType() == ValueType.STRING) {
                    "قيمة uses-split ليست نصًا داخل ${apk.name}"
                }
                val dependencyName = dependency.getValueAsString()?.takeIf { it.isNotBlank() }
                    ?: throw IllegalArgumentException("اسم اعتماد uses-split فارغ داخل ${apk.name}")
                usesSplitNames += dependencyName
            }
            require(usesSplitNames.size <= 1) {
                "يحتوي ${apk.name} على أكثر من uses-split؛ هذا غير مدعوم بأمان."
            }

            ApkSplitSetIdentity(
                packageName = packageName,
                longVersionCode = longVersionCode,
                splitName = splitName,
                isFeatureSplit = isFeatureSplit,
                usesSplitName = usesSplitNames.singleOrNull(),
                configForSplit = configForSplit
            )
        }
    }

    /**
     * Mirrors Android's split dependency rules before a PackageInstaller session
     * is created: one base, consistent package/version, unique split names,
     * feature dependencies present, and config splits attached to feature splits.
     */
    fun validate(members: List<ApkSplitSetIdentity>, expectedPackageName: String) {
        require(members.size in 1..MAX_MEMBERS) { "عدد أعضاء مجموعة APK غير صالح." }
        require(expectedPackageName.isNotBlank()) { "اسم الحزمة المتوقع فارغ." }

        val base = members.first()
        require(base.packageName == expectedPackageName) {
            "اسم الحزمة داخل base.apk لا يطابق بيانات النسخة الاحتياطية."
        }
        require(base.splitName == null) { "أول ملف في مجموعة APK يجب أن يكون base وليس Split." }
        require(!base.isFeatureSplit && base.usesSplitName == null && base.configForSplit == null) {
            "يحتوي base.apk على بيانات اعتماد Split غير صالحة."
        }
        require(base.longVersionCode >= 0L) { "longVersionCode الأساسي غير صالح." }

        val splits = members.drop(1)
        val splitNames = splits.map { member ->
            val name = member.splitName
                ?: throw IllegalArgumentException("أحد ملفات المجموعة ليس base ولا يحمل split name.")
            require(isSafeSplitName(name)) { "اسم Split غير آمن: $name" }
            require(!name.equals("base", ignoreCase = true)) { "لا يجوز تسمية Split باسم base." }
            name
        }
        val foldedNames = splitNames.map { it.lowercase(Locale.ROOT) }
        require(foldedNames.distinct().size == splitNames.size) {
            "توجد أسماء Split مكررة أو متصادمة باختلاف حالة الأحرف."
        }

        splits.forEach { member ->
            require(member.packageName == base.packageName) {
                "اسم الحزمة غير متطابق بين base.apk وأحد ملفات Split."
            }
            require(member.longVersionCode == base.longVersionCode) {
                "versionCode غير متطابق بين base.apk وأحد ملفات Split."
            }
        }

        val featureSplits = splits.filter { it.isFeatureSplit }
        val featuresByName = featureSplits.associateBy { it.splitName!! }

        splits.forEach { member ->
            val name = member.splitName!!
            if (member.isFeatureSplit) {
                require(member.configForSplit == null) {
                    "Feature Split لا يجوز أن يعلن configForSplit: $name"
                }
                member.usesSplitName?.let { dependency ->
                    require(isSafeSplitName(dependency)) { "اسم اعتماد Split غير آمن: $dependency" }
                    require(dependency != name && dependency in featuresByName) {
                        "يعتمد Feature Split $name على Feature غير موجود أو غير صالح: $dependency"
                    }
                }
            } else {
                member.configForSplit?.let { target ->
                    require(isSafeSplitName(target) && target in featuresByName) {
                        "Config Split $name يستهدف Feature غير موجود داخل المجموعة: $target"
                    }
                }
            }
        }

        // A chain of feature dependencies must terminate at the base. Reject
        // cycles here instead of letting PackageInstaller fail later.
        featuresByName.keys.forEach { start ->
            val visited = HashSet<String>()
            var current: String? = start
            while (current != null) {
                require(visited.add(current)) {
                    "توجد دورة اعتماد بين Feature Splits تبدأ من $start."
                }
                current = featuresByName[current]?.usesSplitName
            }
        }
    }

    private fun readOptionalStringAttribute(
        root: com.reandroid.arsc.chunk.xml.ResXmlElement,
        attributeName: String,
        apkName: String
    ): String? {
        val attribute = root.searchAttributeByName(attributeName) ?: return null
        require(attribute.getValueType() == ValueType.STRING) {
            "$attributeName ليس نصًا داخل $apkName"
        }
        return attribute.getValueAsString()?.takeIf { it.isNotBlank() }
            ?: throw IllegalArgumentException("$attributeName فارغ داخل $apkName")
    }

    private fun isSafeSplitName(value: String): Boolean =
        value.length in 1..128 &&
            value.first().let { it in 'A'..'Z' || it in 'a'..'z' || it in '0'..'9' || it == '_' } &&
            value.all {
                it in 'A'..'Z' || it in 'a'..'z' || it in '0'..'9' ||
                    it == '_' || it == '.' || it == '-'
            }
}
