-- Mode Anak dihapus (owner 20 Des 2026: aplikasi hanya remaja).
-- Profil lama bertipe kids menjadi profil remaja biasa.
-- Kolom dipertahankan demi klien lama; nilai selalu false.
update public.viewer_profiles set is_kids = false where is_kids;
