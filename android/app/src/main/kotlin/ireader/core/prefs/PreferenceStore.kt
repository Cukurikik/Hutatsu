package ireader.core.prefs

/**
 * Host-vendored IReader preference surface (ronde 54). The host
 * backs every store with a per-package namespace, so one
 * extension can never read another's preferences through here.
 */
class Preference<T>(
    val key: String,
    val defaultValue: T,
    private val getter: () -> T,
    private val setter: (T) -> Unit,
    private val deleter: () -> Unit = {},
) {
    fun get(): T = getter()
    fun set(value: T) = setter(value)
    fun delete() = deleter()
}

interface PreferenceStore {
    fun getString(key: String, defaultValue: String): Preference<String>
    fun getLong(key: String, defaultValue: Long): Preference<Long>
    fun getInt(key: String, defaultValue: Int): Preference<Int>
    fun getFloat(key: String, defaultValue: Float): Preference<Float>
    fun getBoolean(key: String, defaultValue: Boolean): Preference<Boolean>
    fun getStringSet(
        key: String,
        defaultValue: Set<String>,
    ): Preference<Set<String>>

    /** Object stored as its string form; host keeps it namespaced. */
    fun getObject(key: String, defaultValue: String): Preference<String> =
        getString(key, defaultValue)

    fun getJsonObject(key: String, defaultValue: String): Preference<String> =
        getString(key, defaultValue)

    fun <E : Enum<E>> getEnum(key: String, defaultValue: E): Preference<E>
}
