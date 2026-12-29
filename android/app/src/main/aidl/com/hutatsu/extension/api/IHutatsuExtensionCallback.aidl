package com.hutatsu.extension.api;

/**
 * Asynchronous callback used by HutatsuExtensionService to deliver
 * structured JSON responses or errors back to the host application.
 */
oneway interface IHutatsuExtensionCallback {
    void onSuccess(String requestId, String payloadJson);
    void onError(String requestId, String errorCode, String errorMessage);
}
