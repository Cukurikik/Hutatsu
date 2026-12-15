package dev.brahmkshatriya.echo.common.helpers

import dev.brahmkshatriya.echo.common.models.NetworkRequest
import kotlinx.coroutines.CancellableContinuation
import kotlinx.coroutines.CompletionHandler
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.serialization.Serializable
import okhttp3.Call
import okhttp3.Callback
import okhttp3.Response
import java.io.IOException
import kotlin.coroutines.resume
import kotlin.coroutines.resumeWithException

sealed class ClientException : Exception() {
    open class LoginRequired : ClientException()
    class Unauthorized(val userId: String) : LoginRequired()
    class NotSupported(val operation: String) : ClientException()
}

@Serializable
data class Page<T : Any>(val data: List<T>, val continuation: String?)

sealed class PagedData<T : Any> {
    private val mutex = Mutex()

    abstract fun clear()
    abstract suspend fun loadAllInternal(): List<T>
    abstract suspend fun loadListInternal(continuation: String?): Page<T>
    abstract fun invalidate(continuation: String?)
    abstract fun <R : Any> map(
        block: suspend (Result<List<T>>) -> List<R>
    ): PagedData<R>

    suspend fun loadAll(): List<T> = mutex.withLock { loadAllInternal() }

    suspend fun loadPage(continuation: String?): Page<T> =
        mutex.withLock { loadListInternal(continuation) }

    class Single<T : Any>(
        val load: suspend () -> List<T>
    ) : PagedData<T>() {
        private var loaded = false
        val items: MutableList<T> = mutableListOf()

        private suspend fun loadList(): List<T> {
            if (!loaded) {
                items.addAll(load())
                loaded = true
            }
            return items
        }

        override fun clear() {
            items.clear()
            loaded = false
        }

        override suspend fun loadAllInternal(): List<T> = loadList()

        override suspend fun loadListInternal(
            continuation: String?
        ): Page<T> = Page(loadList(), null)

        override fun invalidate(continuation: String?) = clear()

        override fun <R : Any> map(
            block: suspend (Result<List<T>>) -> List<R>
        ): PagedData<R> = Single { block(runCatching { load() }) }
    }

    class Continuous<T : Any>(
        val load: suspend (continuation: String?) -> Page<T>
    ) : PagedData<T>() {
        private val cache = mutableMapOf<String?, Page<T>>()

        override suspend fun loadListInternal(
            continuation: String?
        ): Page<T> = cache.getOrPut(continuation) { load(continuation) }

        override fun invalidate(continuation: String?) {
            cache.remove(continuation)
        }

        override fun clear() = cache.clear()

        override suspend fun loadAllInternal(): List<T> {
            val out = mutableListOf<T>()
            var page = loadListInternal(null)
            out.addAll(page.data)
            var cont = page.continuation
            var guard = 0
            while (cont != null && guard++ < 1000) {
                page = loadListInternal(cont)
                out.addAll(page.data)
                cont = page.continuation
            }
            return out
        }

        override fun <R : Any> map(
            block: suspend (Result<List<T>>) -> List<R>
        ): PagedData<R> = Continuous { continuation ->
            val result = runCatching { load(continuation) }
            Page(block(result.map { it.data }), result.getOrNull()?.continuation)
        }
    }

    class Concat<T : Any>(
        private vararg val sources: PagedData<T>
    ) : PagedData<T>() {
        init {
            require(sources.isNotEmpty()) { "Concat needs a source" }
        }

        override fun clear() = sources.forEach { it.clear() }

        override suspend fun loadAllInternal(): List<T> =
            sources.flatMap { it.loadAll() }

        override fun <R : Any> map(
            block: suspend (Result<List<T>>) -> List<R>
        ): PagedData<R> = Concat(*sources.map { it.map(block) }.toTypedArray())

        override suspend fun loadListInternal(
            continuation: String?
        ): Page<T> {
            val index = continuation?.substringBefore("_")?.toIntOrNull() ?: 0
            val token = continuation?.substringAfter("_", "")?.ifEmpty { null }
            val source = sources.getOrNull(index)
                ?: return Page(emptyList(), null)
            val page = source.loadPage(token)
            return if (page.continuation != null) {
                Page(page.data, "${index}_${page.continuation}")
            } else if (index + 1 < sources.size) {
                Page(page.data, "${index + 1}_")
            } else {
                Page(page.data, null)
            }
        }

        override fun invalidate(continuation: String?) {
            val index = continuation?.substringBefore("_")?.toIntOrNull() ?: 0
            val token = continuation?.substringAfter("_", "")?.ifEmpty { null }
            sources.getOrNull(index)?.invalidate(token)
        }
    }

    class Suspend<T : Any>(
        private val getter: suspend () -> PagedData<T>
    ) : PagedData<T>() {
        private val mutex = Mutex()
        private var data: PagedData<T>? = null

        private suspend fun data(): PagedData<T> =
            data ?: mutex.withLock { data ?: getter().also { data = it } }

        override fun clear() {
            data?.clear()
        }

        override suspend fun loadAllInternal(): List<T> = data().loadAll()

        override fun <R : Any> map(
            block: suspend (Result<List<T>>) -> List<R>
        ): PagedData<R> = Suspend { data().map(block) }

        override suspend fun loadListInternal(
            continuation: String?
        ): Page<T> = data().loadPage(continuation)

        override fun invalidate(continuation: String?) {
            data?.invalidate(continuation)
        }
    }

    companion object {
        fun <T : Any> empty(): Single<T> = Single { emptyList() }
    }
}

class Injectable<T>(
    private val getter: () -> T,
    private var injections: List<suspend T.() -> Unit>
) {
    val data: Lazy<Result<T>> = lazy { runCatching { getter() } }
    private val mutex = Mutex()
    private val injectionsMap = mutableMapOf<String, suspend T.() -> Unit>()

    val value: T? get() = data.value.getOrNull()

    suspend fun value(): Result<T> = runCatching {
        mutex.withLock {
            val t = data.value.getOrThrow()
            injections.forEach { it(t) }
            injections = emptyList()
            injectionsMap.values.forEach { it(t) }
            injectionsMap.clear()
            t
        }
    }

    suspend fun injectOrRun(id: String, block: suspend T.() -> Unit) {
        if (data.isInitialized()) {
            data.value.getOrThrow().block()
        } else {
            mutex.withLock { injectionsMap[id] = block }
        }
    }

    @Suppress("UNCHECKED_CAST")
    fun <R> casted(): Injectable<R> {
        val self = this
        return Injectable({ self.data.value.getOrThrow() as R }, emptyList())
    }
}

class ContinuationCallback(
    private val call: Call,
    private val continuation: CancellableContinuation<Response>
) : Callback, CompletionHandler {
    override fun onResponse(call: Call, response: Response) {
        continuation.resume(response)
    }

    override fun onFailure(call: Call, e: IOException) {
        if (!call.isCanceled()) continuation.resumeWithException(e)
    }

    override fun invoke(cause: Throwable?) {
        try {
            call.cancel()
        } catch (_: Throwable) {
        }
    }

    companion object {
        suspend fun Call.await(): Response =
            suspendCancellableCoroutine { continuation ->
                val callback = ContinuationCallback(this, continuation)
                enqueue(callback)
                continuation.invokeOnCancellation(callback)
            }
    }
}

sealed interface WebViewRequest<T> {
    val initialUrl: NetworkRequest
    val stopUrlRegex: Regex
    val maxTimeout: Long get() = 15_000L
    val dontCache: Boolean get() = false

    interface Headers<T> : WebViewRequest<T> {
        val interceptUrlRegex: Regex
        suspend fun onStop(requests: List<NetworkRequest>): T?
    }

    interface Cookie<T> : WebViewRequest<T> {
        suspend fun onStop(url: NetworkRequest, cookie: String): T?
    }

    interface Evaluate<T> : WebViewRequest<T> {
        val javascriptToEvaluate: String
        val javascriptToEvaluateOnPageStart: String?
        suspend fun onStop(url: NetworkRequest, data: String?): T?
    }
}

interface WebViewClient {
    suspend fun await(
        showWebView: Boolean,
        reason: String,
        request: WebViewRequest<String>
    ): Result<String?>
}
