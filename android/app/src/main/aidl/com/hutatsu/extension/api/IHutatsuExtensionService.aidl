package com.hutatsu.extension.api;

import com.hutatsu.extension.api.IHutatsuExtensionCallback;

/**
 * Stable Binder IPC contract between the Hutatsu host application and
 * an independently installed secondary extension APK.
 *
 * All request/response payloads are versioned JSON strings to avoid
 * Parcelable classloader coupling across APK boundaries.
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
}
