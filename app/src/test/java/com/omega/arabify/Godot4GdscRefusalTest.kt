package com.omega.arabify

import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Assume.assumeTrue
import org.junit.Test
import java.io.File
import java.util.zip.ZipFile

/** Godot 4 scripts (GDSC version 101, zstd body) must be refused untouched: the stage only knows Godot 3 v13. */
class Godot4GdscRefusalTest {
    @Test fun godot4HeaderIsRefused() {
        val header = byteArrayOf('G'.code.toByte(), 'D'.code.toByte(), 'S'.code.toByte(), 'C'.code.toByte(), 0x65, 0, 0, 0) + ByteArray(40)
        assertFalse(GdscV13.isGdsc(header))
        assertNull(GdscV13.parse(header))
    }

    /** Real Pokewilds 0.10 (Godot 4, publisher GitHub release). Local only: the 285 MB APK is not in CI. */
    @Test fun realPokewildsIsRefusedByEveryGdcAndTheMemberStage() {
        val path = System.getenv("ARABIFY_POKEWILDS_APK")
        assumeTrue("ARABIFY_POKEWILDS_APK not set", path != null)
        val apk = File(path!!)
        var gdc = 0
        ZipFile(apk).use { z ->
            for (e in z.entries()) {
                if (e.isDirectory || !e.name.endsWith(".gdc")) continue
                val b = z.getInputStream(e).use { it.readBytes() }
                assertNull(e.name, GdscV13.parse(b)); gdc++
            }
        }
        assertTrue(gdc > 100)
        val out = File.createTempFile("pwild", ".apk"); out.delete()
        assertNull(runBlocking { Godot3GdscMemberLocalizer.transform(apk, out, null) { "x y z" } })
        println("POKEWILDS gdc=$gdc all refused")
    }
}
