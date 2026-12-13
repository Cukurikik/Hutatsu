package com.hutatsu.app.ireader

import ireader.core.source.CatalogSource

/**
 * Registry of loaded IReader sources (ronde 54), keyed by source
 * id. One APK is one source; re-registering a package replaces
 * its previous source. Separate from every other ecosystem's
 * registry so ids never collide across ecosystems.
 */
object IReaderSourceManager {

    private val sources = LinkedHashMap<Long, CatalogSource>()
    private val extensions = ArrayList<IReaderLoadedExtension>()

    @Synchronized
    fun register(ext: IReaderLoadedExtension) {
        val previous = extensions.find { it.pkg == ext.pkg }
        if (previous != null) {
            sources.remove(previous.source.id)
            extensions.remove(previous)
        }
        extensions.add(ext)
        sources[ext.source.id] = ext.source
    }

    @Synchronized
    fun get(id: Long): CatalogSource? = sources[id]

    @Synchronized
    fun installed(): List<IReaderLoadedExtension> = extensions.toList()

    @Synchronized
    fun all(): List<CatalogSource> = sources.values.toList()
}
