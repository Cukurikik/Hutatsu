package com.hutatsu.extension.api;

import com.hutatsu.extension.api.IHutatsuExtensionCallback;

/**
 * Stable Binder IPC contract between the Hutatsu host application and
 * an independently installed secondary extension APK.
 *
 * All request/response payloads are versioned JSON strings to avoid
 * Parcelable classloader coupling across APK boundaries.
 *
 * Backward compatibility: methods are only ever appended at the end
 * of this interface. Existing API 1 methods never change signature
 * or position, so an API 1 extension keeps working with a newer host
 * and a newer extension's extra methods are simply never called by
 * an older host. The host gates binding on the declared
 * `hutatsu.extension.api_version` metadata (see HutatsuExtensionApi).
 */
interface IHutatsuExtensionService {
    void getExtensionInfo(String requestId, IHutatsuExtensionCallback callback);
    void getSources(String requestId, IHutatsuExtensionCallback callback);

    void getPopular(String requestId, String requestJson, IHutatsuExtensionCallback callback);
    void search(String requestId, String requestJson, IHutatsuExtensionCallback callback);
    void getDetails(String requestId, String requestJson, IHutatsuExtensionCallback callback);

    // Manga / Comic
    void getChapters(String requestId, String requestJson, IHutatsuExtensionCallback callback);
    void getPages(String requestId, String requestJson, IHutatsuExtensionCallback callback);

    // Anime / Movie / Drama
    void getEpisodes(String requestId, String requestJson, IHutatsuExtensionCallback callback);
    void getVideoSources(String requestId, String requestJson, IHutatsuExtensionCallback callback);

    // Music
    void getMusicMetadata(String requestId, String requestJson, IHutatsuExtensionCallback callback);
    void getAudioSources(String requestId, String requestJson, IHutatsuExtensionCallback callback);

    // Novel
    void getNovelChapters(String requestId, String requestJson, IHutatsuExtensionCallback callback);
    void getChapterContent(String requestId, String requestJson, IHutatsuExtensionCallback callback);

    // Cancellation
    void cancelRequest(String requestId);

    // Capabilities (appended after API 1; optional for extensions).
    // Returns JSON: {"apiVersion":1,"capabilities":["search",...]}.
    // Extensions built against API 1 without this method answer with
    // a RemoteException/unknown-transaction, which the host treats as
    // "capabilities unknown" instead of failing the extension.
    void getCapabilities(String requestId, IHutatsuExtensionCallback callback);
}
