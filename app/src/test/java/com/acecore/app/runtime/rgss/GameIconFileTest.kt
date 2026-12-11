package com.acecore.app.runtime.rgss

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import java.io.File

class GameIconFileTest {
    @get:Rule val tmp = TemporaryFolder()

    @Test fun findsTheIconTheGameNamedWithoutAnExtension() {
        val game = tmp.newFolder("game")
        val png = File(game, "Graphics/Items/REPEL.png").apply { parentFile!!.mkdirs(); writeBytes(byteArrayOf(1)) }
        assertEquals(png.canonicalFile, gameIconFile(game, "Graphics/Items/REPEL"))
        assertEquals(png.canonicalFile, gameIconFile(game, "Graphics\\Items\\REPEL"))
        assertEquals(png.canonicalFile, gameIconFile(game, "Graphics/Items/REPEL.png"))
    }

    @Test fun noFileMeansNoIcon() {
        val game = tmp.newFolder("game")
        assertNull(gameIconFile(game, "Graphics/Items/MISSING"))
        assertNull(gameIconFile(game, ""))
        File(game, "Graphics/Items").mkdirs()
        assertNull("a folder is not an icon", gameIconFile(game, "Graphics/Items"))
    }

    @Test fun pathsOutsideTheGameFolderAreRefused() {
        val game = tmp.newFolder("game")
        File(tmp.root, "secret.png").writeBytes(byteArrayOf(1))
        assertNull(gameIconFile(game, "../secret"))
        assertNull(gameIconFile(game, "Graphics/../../secret"))
    }
}
