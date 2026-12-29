package com.hutatsu.extension.api;

import com.hutatsu.extension.api.IHutatsuExtensionCallback;

/**
 * Host-side mirror of the Hutatsu secondary extension Binder IPC contract.
 */
interface IHutatsuExtensionService {
    void getExtensionInfo(String requestId, IHutatsuExtensionCallback callback);
    void getSources(String requestId, IHutatsuExtensionCallback callback);

    void getPopular(String requestId, String requestJson, IHutatsuExtensionCallback callback);
    void search(String requestId, String requestJson, IHutatsuExtensionCallback callback);
    void getDetails(String requestId, String requestJson, IHutatsuExtensionCallback callback);

    void getChapters(String requestId, String requestJson, IHutatsuExtensionCallback callback);
    void getPages(String requestId, String requestJson, IHutatsuExtensionCallback callback);

    void getEpisodes(String requestId, String requestJson, IHutatsuExtensionCallback callback);
    void getVideoSources(String requestId, String requestJson, IHutatsuExtensionCallback callback);

    void getMusicMetadata(String requestId, String requestJson, IHutatsuExtensionCallback callback);
    void getAudioSources(String requestId, String requestJson, IHutatsuExtensionCallback callback);

    void getNovelChapters(String requestId, String requestJson, IHutatsuExtensionCallback callback);
    void getChapterContent(String requestId, String requestJson, IHutatsuExtensionCallback callback);

    void cancelRequest(String requestId);
}
