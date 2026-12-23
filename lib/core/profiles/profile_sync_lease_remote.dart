// Shim: ProfileSyncLeaseRemote pindah ke core/sync (RB6 isi ulang 19,
// pasangan profiles<->sync putus). Importir baru pakai path sync.
export '../sync/profile_sync_lease_remote.dart';
