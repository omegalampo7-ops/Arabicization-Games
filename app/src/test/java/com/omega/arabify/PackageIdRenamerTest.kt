package com.omega.arabify

import com.reandroid.apk.ApkModule
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File

class PackageIdRenamerTest {
    @Test
    fun alongsideNameSitsUnderTheOriginal() {
        assertEquals(
            "com.joeld.minesweeper.arabify",
            PackageIdRenamer.alongsidePackageName("com.joeld.minesweeper"),
        )
    }

    @Test
    fun rewriteChangesManifestAndTableAndLeavesTheSourceAlone() {
        val fixture = ArscFixtureBuilder.build()
        val output = File.createTempFile("arabify-alongside", ".apk")
        val newName = "com.omega.arabify.arscfixture.arabify"

        PackageIdRenamer.rewritePackageName(fixture, output, newName)

        assertTrue("no output written", output.isFile && output.length() > 0)
        ApkModule.loadApkFile(output).use { module ->
            module.setLoadDefaultFramework(false)
            assertEquals(newName, module.androidManifestBlock?.packageName)
            val names = module.getTableBlock()?.listPackages()?.map { it.name }.orEmpty()
            assertTrue(names.toString(), names.isNotEmpty())
            assertTrue(names.toString(), names.all { it == newName })
        }
        ApkModule.loadApkFile(fixture).use { module ->
            module.setLoadDefaultFramework(false)
            assertEquals("com.omega.arabify.arscfixture", module.androidManifestBlock?.packageName)
        }
    }
}
