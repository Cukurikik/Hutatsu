package dev.brahmkshatriya.echo.common.settings

sealed interface Setting {
    val title: String
    val key: String
}

data class SettingCategory(
    override val title: String,
    override val key: String,
    val items: List<Setting>
) : Setting

data class SettingItem(
    override val title: String,
    override val key: String,
    val summary: String? = null
) : Setting

data class SettingList(
    override val title: String,
    override val key: String,
    val summary: String? = null,
    val entryTitles: List<String>,
    val entryValues: List<String>,
    val defaultEntryIndex: Int? = null
) : Setting

data class SettingMultipleChoice(
    override val title: String,
    override val key: String,
    val summary: String? = null,
    val entryTitles: List<String>,
    val entryValues: List<String>,
    val defaultEntryIndices: Set<Int>? = null
) : Setting

data class SettingOnClick(
    override val title: String,
    override val key: String,
    val summary: String? = null,
    val onClick: suspend () -> Unit
) : Setting

data class SettingSlider(
    override val title: String,
    override val key: String,
    val summary: String? = null,
    val defaultValue: Int? = null,
    val from: Int,
    val to: Int,
    val steps: Int? = null,
    val allowOverride: Boolean = false
) : Setting

data class SettingSwitch(
    override val title: String,
    override val key: String,
    val summary: String? = null,
    val defaultValue: Boolean
) : Setting

data class SettingTextInput(
    override val title: String,
    override val key: String,
    val summary: String? = null,
    val defaultValue: String? = null
) : Setting

interface Settings {
    fun getString(key: String): String?
    fun putString(key: String, value: String?)
    fun getStringSet(key: String): Set<String>?
    fun putStringSet(key: String, value: Set<String>?)
    fun getInt(key: String): Int?
    fun putInt(key: String, value: Int?)
    fun getBoolean(key: String): Boolean?
    fun putBoolean(key: String, value: Boolean?)
}
