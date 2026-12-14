package com.hutatsu.app

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Assert.assertThrows
import org.junit.Test

class TorrentFileSelectionTest {
    private val sizes = longArrayOf(100, 900, 400, 800)
    private val names = arrayOf(
        "episode1.mkv",
        "episode2.mkv",
        "episode3.mkv",
        "episode4.mkv",
    )

    private fun select(requested: Int?): Int = TorrentFileSelection.select(
        sizes.size,
        requested,
        { sizes[it] },
        { names[it] },
    )

    @Test
    fun omittedIndex_keepsLargestVideo() {
        assertEquals(1, select(null))
    }

    @Test
    fun explicitIndexZero_winsOverLargerFiles() {
        assertEquals(0, select(0))
    }

    @Test
    fun explicitIndexThree_winsOverLargerFiles() {
        assertEquals(3, select(3))
    }

    @Test
    fun explicitSmallerEpisode_wins() {
        assertEquals(2, select(2))
    }

    @Test
    fun outOfRangeIndex_isRejected() {
        assertThrows(IllegalArgumentException::class.java) { select(-1) }
        assertThrows(IllegalArgumentException::class.java) { select(8) }
    }

    @Test
    fun nonVideoIndex_isRejected() {
        val files = arrayOf("episode.mkv", "notes.txt")
        val threw = runCatching {
            TorrentFileSelection.select(
                2,
                1,
                { 10L },
                { files[it] },
            )
        }.exceptionOrNull()
        assertEquals("not_a_video_file", threw?.message)
    }

    @Test
    fun noVideoFile_isRejected() {
        val threw = runCatching {
            TorrentFileSelection.select(
                1,
                null,
                { 10L },
                { "readme.txt" },
            )
        }.exceptionOrNull()
        assertEquals("no_video_in_torrent", threw?.message)
    }

    // Ronde 58: batch episode selection. An explicit episode
    // must select that episode's file — never silently the
    // largest video, which is a different episode.
    private fun selectEpisode(names: Array<String>, episode: Int): Int =
        TorrentFileSelection.select(
            names.size,
            null,
            episode,
            { 1000L },
            { names[it] },
        )

    @Test
    fun batchEpisode_selectsMatchingFileNotLargest() {
        val batch = arrayOf(
            "[G] Show - 01 [1080p].mkv",
            "[G] Show - 02 [1080p].mkv",
            "[G] Show S01E07 [1080p].mkv",
            "[G] Show - 08 [1080p].mkv",
        )
        assertEquals(2, selectEpisode(batch, 7))
        assertEquals(1, selectEpisode(batch, 2))
    }

    @Test
    fun batchEpisode_patterns() {
        val batch = arrayOf(
            "Show EP03.mkv",
            "Show [04].mkv",
            "Show - 05v2.mkv",
            "06 - Show.mkv",
        )
        assertEquals(0, selectEpisode(batch, 3))
        assertEquals(1, selectEpisode(batch, 4))
        assertEquals(2, selectEpisode(batch, 5))
        assertEquals(3, selectEpisode(batch, 6))
    }

    @Test
    fun batchEpisode_specialsAndSamplesNeverMatch() {
        val batch = arrayOf(
            "Show - 07.5 [1080p].mkv",
            "Show NCOP07.mkv",
            "Show - 07 sample.mkv",
        )
        val threw = runCatching { selectEpisode(batch, 7) }
            .exceptionOrNull()
        assertEquals("episode_file_not_found", threw?.message)
    }

    @Test
    fun batchEpisode_ambiguousOrMissingFailsHonestly() {
        val batch = arrayOf(
            "[A] Show - 07.mkv",
            "[B] Show - 07.mkv",
        )
        val threw = runCatching { selectEpisode(batch, 7) }
            .exceptionOrNull()
        assertEquals("episode_file_not_found", threw?.message)
        val missing = runCatching { selectEpisode(batch, 9) }
            .exceptionOrNull()
        assertEquals("episode_file_not_found", missing?.message)
    }

    @Test
    fun singleVideoWinsWhateverTheEpisode() {
        assertEquals(0, selectEpisode(arrayOf("movie.mkv"), 1))
    }

    @Test
    fun fileInside_rejectsTraversal() {
        val root = File("/tmp/hutatsu-torrent-root")
        val inside = TorrentFileSelection.fileInside(root, "a/b.mkv")
        assertTrue(inside.path.startsWith(root.canonicalPath))
        val threw = runCatching {
            TorrentFileSelection.fileInside(root, "../escape.mkv")
        }.exceptionOrNull()
        assertEquals("path_outside_torrent_dir", threw?.message)
    }
}
