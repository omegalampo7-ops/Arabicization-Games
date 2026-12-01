package com.omega.arabify

import java.io.ByteArrayOutputStream
import java.nio.ByteBuffer
import java.nio.ByteOrder

/**
 * Godot 3.x `project.binary` (ECFG) reader and a narrow patcher for the
 * `locale/translations` setting. Layout from Godot 3.5
 * core/project_settings.cpp (_load/_save_settings_binary), checked on the real
 * Ball2Box build 68 file: "ECFG", u32 count, then per setting a u32-length key
 * and a u32-length encoded Variant. `locale/translations` is a
 * POOL_STRING_ARRAY (Variant type 23): u32 type, u32 count, then per string a
 * u32 length, UTF-8 bytes, zero padding to 4 bytes. Anything unexpected
 * returns null so the caller keeps the original file.
 */
internal object GodotProjectBinary {
    private const val POOL_STRING_ARRAY = 23
    const val TRANSLATIONS_KEY = "locale/translations"

    data class Setting(val key: String, val value: ByteArray)

    fun parse(data: ByteArray): List<Setting>? {
        try {
            if (data.size < 8 || String(data, 0, 4, Charsets.ISO_8859_1) != "ECFG") return null
            val b = ByteBuffer.wrap(data).order(ByteOrder.LITTLE_ENDIAN)
            val count = b.getInt(4)
            if (count < 0 || count > 100_000) return null
            var p = 8
            val out = ArrayList<Setting>(count)
            repeat(count) {
                val kl = b.getInt(p); p += 4
                if (kl < 0 || p + kl > data.size) return null
                val key = String(data, p, kl, Charsets.UTF_8); p += kl
                val vl = b.getInt(p); p += 4
                if (vl < 0 || p + vl > data.size) return null
                out += Setting(key, data.copyOfRange(p, p + vl)); p += vl
            }
            return if (p == data.size) out else null
        } catch (_: IndexOutOfBoundsException) {
            return null
        }
    }

    fun write(settings: List<Setting>): ByteArray {
        val out = ByteArrayOutputStream()
        fun int(v: Int) { out.write(ByteBuffer.allocate(4).order(ByteOrder.LITTLE_ENDIAN).putInt(v).array()) }
        out.write("ECFG".toByteArray(Charsets.ISO_8859_1))
        int(settings.size)
        for (s in settings) {
            val k = s.key.toByteArray(Charsets.UTF_8)
            int(k.size); out.write(k)
            int(s.value.size); out.write(s.value)
        }
        return out.toByteArray()
    }

    fun decodeStringArray(value: ByteArray): List<String>? {
        try {
            val b = ByteBuffer.wrap(value).order(ByteOrder.LITTLE_ENDIAN)
            if (b.getInt(0) != POOL_STRING_ARRAY) return null
            val n = b.getInt(4)
            if (n < 0 || n > 100_000) return null
            var p = 8
            val out = ArrayList<String>(n)
            repeat(n) {
                val l = b.getInt(p); p += 4
                if (l < 0 || p + l > value.size) return null
                out += String(value, p, l, Charsets.UTF_8)
                p += l + (4 - l % 4) % 4
            }
            return if (p == value.size) out else null
        } catch (_: IndexOutOfBoundsException) {
            return null
        }
    }

    fun encodeStringArray(values: List<String>): ByteArray {
        val out = ByteArrayOutputStream()
        fun int(v: Int) { out.write(ByteBuffer.allocate(4).order(ByteOrder.LITTLE_ENDIAN).putInt(v).array()) }
        int(POOL_STRING_ARRAY); int(values.size)
        for (v in values) {
            val bytes = v.toByteArray(Charsets.UTF_8)
            int(bytes.size); out.write(bytes)
            repeat((4 - bytes.size % 4) % 4) { out.write(0) }
        }
        return out.toByteArray()
    }

    fun translations(data: ByteArray): List<String>? =
        parse(data)?.firstOrNull { it.key == TRANSLATIONS_KEY }?.value?.let(::decodeStringArray)

    /**
     * Adds [path] to `locale/translations`, keeping every other setting
     * byte-identical. Returns null when the setting is missing or malformed;
     * returns the input when the path is already listed.
     */
    fun withTranslation(data: ByteArray, path: String): ByteArray? {
        val settings = parse(data) ?: return null
        val index = settings.indexOfFirst { it.key == TRANSLATIONS_KEY }
        if (index < 0) return null
        val current = decodeStringArray(settings[index].value) ?: return null
        if (path in current) return data
        val patched = settings.toMutableList()
        patched[index] = Setting(TRANSLATIONS_KEY, encodeStringArray(current + path))
        val result = write(patched)
        return if (translations(result) == current + path) result else null
    }
}
