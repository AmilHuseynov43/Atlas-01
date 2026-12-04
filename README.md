# CTF OTAĞI #1 — ATLAS-01 (8/10)

**Ssenari:** Atlas Logistics adlı logistika şirkətinin daxili serveri. Kəşfdən başlayıb
istifadəçi və root səviyyəsinə qalxmalı, iki flag-ı tapmalısan.

- **Səviyyə:** 8/10
- **Format:** tək Ubuntu VM
- **Vaxt hədəfi:** 2–3 saat
- **Flag-lar:** `user.txt` və `root.txt` (`user{...}` / `root{...}` formatında)

> Bu otaqda ipucu siyahısı **yoxdur**. Hansı boşluqların olduğunu demirəm — kəşf sənin işindir.

---

## Tələblər

- **Ubuntu Server 22.04 / 24.04 / 26.04** VM — 2 GB RAM, 2 vCPU
- **2 şəbəkə adapteri:**
  - Adapter 1: **NAT** (yalnız `apt` üçün; quraşdırmadan sonra söndürə bilərsən)
  - Adapter 2: **Host-only** (Kali ilə eyni virtual şəbəkə)
- Kali VM də **host-only** adapterdə olmalıdır

---

## Quraşdırma

1. VM-i aç, snapshot al: `temiz-ubuntu`.
   ```
2. Əgər VM-də köhnə lablar (Server #1 / #2) qalıbsa, əvvəlcə təmizlə:
   ```bash
   sudo bash reset-vm.sh
   ```
   və ya təmiz Ubuntu snapshot-ına qayıt. `setup.sh` port 80 məşğul olarsa dayanacaq.
3. Otağı qur:
   ```bash
   sudo bash setup.sh
   ```
4. Sonda çıxan **host-only** IP-ni qeyd et (adətən `192.168.x.x`).
5. Snapshot al: `atlas-baslangic`.
6. Tövsiyə: NAT adapterini söndür — hədəf internetə çıxmasın.

> `setup.sh` hər işə salındıqda flag-ları **yenidən** yaradır. Serveri bir dəfə qur,
> sonra oyna. Sıfırdan başlamaq lazımdırsa əvvəlcə snapshot-a qayıt və ya
> `reset-vm.sh` işlət (sonra yenidən `setup.sh`).

---

## Scope

- Yalnız bu VM-i skan et. Başqa heç bir ünvana toxunma.
- Hədəf internetə çıxmasın; bu, qəsdən zəif lab mühitidir.
- 2 flag: `user.txt` (istifadəçi səviyyəsi) və `root.txt` (root).
- Flag formatı: `user{...}` / `root{...}`.

---

## Qaydalar

1. `setup.sh` həlli özündə saxlayır — **oxuma**, tap.
2. İlişsən: 10 dəqiqə qaydası — dayan, qeydlərə bax, başqa vektora keç.
3. Hər addımı yaz: nə yoxladın, nə gördün, nə çıxardın.
4. Labı bitirdikdən sonra `atlas-baslangic` snapshot-ına qayıt (təmiz təkrar üçün).

---
