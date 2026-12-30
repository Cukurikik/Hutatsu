package com.hutatsu.app.extension

/**
 * Status kompatibilitas versi API extension APK sekunder.
 *
 * [wireName] adalah nama stabil yang dikirim ke Dart lewat
 * MethodChannel; jangan diubah tanpa mengubah model Dart.
 */
enum class ExtensionApiCompatibility(val wireName: String) {
    COMPATIBLE("compatible"),
    TOO_OLD("tooOld"),
    TOO_NEW("tooNew"),
    INVALID("invalid"),
}

/** Hasil penilaian satu versi API extension. */
data class ExtensionApiVerdict(
    val apiVersion: Int?,
    val status: ExtensionApiCompatibility,
    val reason: String?,
) {
    /** Hanya extension [ExtensionApiCompatibility.COMPATIBLE] boleh bind. */
    val canBind: Boolean get() = status == ExtensionApiCompatibility.COMPATIBLE
}

/**
 * Satu-satunya sumber rentang versi API extension yang didukung host.
 *
 * Discovery ([HutatsuExtensionDiscovery]), klien bind
 * (`SecondaryExtensionClient`), bridge, dan IPC client WAJIB menilai
 * versi lewat [evaluate] — jangan menduplikasi konstanta MIN/MAX di
 * tempat lain. Menaikkan MAX hanya boleh setelah kontrak AIDL versi
 * baru terbukti backward-compatible (metode baru ditambah di akhir
 * interface, metode API 1 tidak berubah).
 */
object HutatsuExtensionApi {
    const val MIN_SUPPORTED_API_VERSION = 1
    const val MAX_SUPPORTED_API_VERSION = 1

    /** Metadata manifest yang menyatakan versi API extension. */
    const val META_API_VERSION = "hutatsu.extension.api_version"

    fun evaluate(apiVersion: Int?): ExtensionApiVerdict = when {
        apiVersion == null || apiVersion < 0 -> ExtensionApiVerdict(
            apiVersion = apiVersion,
            status = ExtensionApiCompatibility.INVALID,
            reason = "Versi API extension tidak valid " +
                "(metadata ${META_API_VERSION} hilang atau rusak). " +
                "Pasang ulang extension dari repositori resmi.",
        )
        apiVersion < MIN_SUPPORTED_API_VERSION -> ExtensionApiVerdict(
            apiVersion = apiVersion,
            status = ExtensionApiCompatibility.TOO_OLD,
            reason = "Versi API extension $apiVersion terlalu lama " +
                "(Hutatsu mendukung API $MIN_SUPPORTED_API_VERSION" +
                "–$MAX_SUPPORTED_API_VERSION). Perbarui extension.",
        )
        apiVersion > MAX_SUPPORTED_API_VERSION -> ExtensionApiVerdict(
            apiVersion = apiVersion,
            status = ExtensionApiCompatibility.TOO_NEW,
            reason = "Versi API extension $apiVersion lebih baru " +
                "dari yang didukung Hutatsu " +
                "(maksimum API $MAX_SUPPORTED_API_VERSION). " +
                "Perbarui Hutatsu.",
        )
        else -> ExtensionApiVerdict(
            apiVersion = apiVersion,
            status = ExtensionApiCompatibility.COMPATIBLE,
            reason = null,
        )
    }

    /**
     * Baca versi API dari metadata manifest. Nilai yang bukan bilangan
     * bulat (mis. string) dinilai tidak valid, bukan ditebak.
     */
    fun readApiVersion(meta: android.os.Bundle?): Int? {
        val raw = meta?.get(META_API_VERSION) ?: return null
        return (raw as? Number)?.takeIf {
            it.toDouble() % 1.0 == 0.0
        }?.toInt()
    }
}
