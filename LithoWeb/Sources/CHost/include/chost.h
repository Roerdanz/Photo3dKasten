// Funktionen, die der Web Worker (Web/src/worker.js) bereitstellt.
#ifndef CHOST_H
#define CHOST_H
#include <stdint.h>

#define HOST_IMPORT(name) __attribute__((import_module("host"), import_name(name)))

/// Antwort als JSON (UTF-8)
HOST_IMPORT("result") void host_result(const void *json, int32_t length);
/// Binärdaten mit Namen, z. B. eine fertige Datei. Nur während des Aufrufs gültig.
HOST_IMPORT("emit") void host_emit(const void *name, int32_t nameLength, const void *data, int32_t length);
/// Fortschritt einer Serie
HOST_IMPORT("progress") void host_progress(int32_t done, int32_t total);

#endif
