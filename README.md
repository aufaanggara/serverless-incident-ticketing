# Serverless Security Incident Ticketing System

Komputasi Awan, Track C (Serverless), AWS Learner Lab, region `us-east-1`
Muhammad Falah Aufa Anggara, NIM 24/540500/TK/59995

Sistem tiket insiden keamanan (login mencurigakan, phishing, malware) dengan operasi CRUD lewat HTTPS.
Dirancang dengan prinsip blue team: akses seminimal mungkin, semua aktivitas tercatat, pola mencurigakan memicu alarm.

- **Video demo:** https://drive.google.com/drive/folders/1tax7RgaBC4AKvI-j2LC71MuNXcvwWDmF?usp=sharing
- **Repository:** https://github.com/aufaanggara/serverless-incident-ticketing

## Arsitektur (as-built)

![Arsitektur](docs/architecture_diagram.png)

Alur: `Client → Lambda Function URL (HTTPS) → AWS Lambda (Python 3.12) → DynamoDB`.
Lambda memakai IAM LabRole dan menulis log JSON ke CloudWatch Logs; metric filter + alarm mendeteksi lonjakan input tidak valid.

### Layanan AWS yang dipakai

| Layanan | Peran | Status |
|---|---|---|
| Lambda Function URL | Endpoint HTTPS semua route | Dipakai, auth `NONE` saat uji lalu `AWS_IAM` |
| AWS Lambda (`incident-api`) | Routing, CRUD, validasi, log JSON | Dipakai |
| DynamoDB (`incidents`) | Penyimpanan, `PAY_PER_REQUEST` | Dipakai |
| IAM LabRole | Execution role Lambda | Dipakai (izin luas bawaan lab) |
| CloudWatch Logs, Metrics, Alarm | Log, metric filter `ValidationFailed`, alarm `incident-validation-failed` | Dipakai, alarm terbukti `ALARM` |
| CloudTrail | Audit API (pada diagram) | Hanya rancangan, tidak didemokan |

## Endpoint API

| Operasi | Method dan path | Sukses / error |
|---|---|---|
| Create | `POST /incidents` | 201 / 400 |
| Read (list) | `GET /incidents` | 200 |
| Read (satu) | `GET /incidents/{id}` | 200 / 400, 404 |
| Update | `PUT /incidents/{id}` (title, description, severity, status) | 200 / 400, 404 |
| Delete | `DELETE /incidents/{id}` | 200 / 400, 404 |

Entitas `incident`: `incident_id` (UUID), `title` (wajib, maks 100), `description` (maks 1000), `severity` (low/medium/high/critical), `status` (open/investigating/resolved), `reported_by`, `created_at`, `updated_at`.

## Struktur repository

```
src/lambda_function.py   handler CRUD (DynamoDB)
tests/test_local.py      tes lokal
scripts/deploy_all.sh    deploy ulang semua resource
scripts/test_api.sh      uji CRUD dan validasi dengan curl
scripts/cleanup_all.sh   hapus semua resource
docs/                    diagram arsitektur dan design brief
evidence/                screenshot bukti pengujian
```

## Langkah deployment

Sandbox Learner Lab menghapus semua resource saat sesi berakhir, jadi deployment dibuat dapat diulang lewat script.

1. Start Lab, buka AWS Console (us-east-1), lalu buka **CloudShell**.
2. `git clone https://github.com/aufaanggara/serverless-incident-ticketing.git && cd serverless-incident-ticketing`
3. `bash scripts/deploy_all.sh` (tabel, Lambda, Function URL, metric filter, alarm).
4. `bash scripts/test_api.sh` untuk menguji semua route.
5. Setelah selesai uji, kunci URL: `aws lambda update-function-url-config --function-name incident-api --auth-type AWS_IAM --region us-east-1`

**Catatan:** `dynamodb:CreateTable` ditolak untuk role `voclabs`. Solusinya, `deploy_all.sh` membuat tabel lewat fungsi Lambda sementara (`make-table`) yang berjalan dengan LabRole, lalu fungsi itu dihapus.

## Pengujian dan bukti (folder `evidence/`)

| Bukti | Isi |
|---|---|
| `ss1` | Tabel `incidents` dibuat lewat Lambda + LabRole |
| `ss2` | Function URL aktif, URL tidak ditampilkan |
| `ss3` | CRUD lengkap: POST, GET list, GET one, PUT, DELETE, lalu 404 |
| `ss4` | Uji keamanan: severity invalid, field asing, JSON rusak, ID non-UUID, route asing, title terlalu panjang (400/404) |
| `ss5` | Persistence (data tetap setelah redeploy kode), failure (tabel salah, 500 generik), recovery (200) |
| `ss6` | Log JSON `validation_failed` di CloudWatch |
| `ss7` | Alarm `incident-validation-failed` berstatus `ALARM` setelah 10 request invalid |
| `ss8` | Function URL `AWS_IAM`: request anonim mendapat 403 |
| `ss9` | Deploy ulang dari nol dengan `deploy_all.sh` lalu `test_api.sh` lolos (reproducible) |
| `ss10` | Verifikasi cleanup: tabel DynamoDB kosong, tidak ada fungsi `incident*` |

## Keamanan

- Tidak ada access key di kode atau repository; akses lewat execution role.
- Validasi input: nilai enum, panjang teks, field tidak dikenal, ID non-UUID, JSON rusak. Error internal tidak dibocorkan (500 generik).
- Pemantauan: log JSON terstruktur, metric filter, alarm.
- Function URL dibuka publik (`NONE`) hanya saat pengujian, lalu dikunci ke `AWS_IAM`.

## Keterbatasan dan trade-off

- LabRole memberi izin sangat luas. *Least privilege* (role khusus hanya untuk tabel `incidents`) baru rancangan produksi, belum diterapkan.
- Function URL lebih sederhana dari API Gateway, tetapi tanpa throttling, API key, atau WAF bawaan. Reserved concurrency belum diterapkan.
- CloudTrail dan notifikasi SNS belum diaktifkan.
- Endpoint `GET /incidents` memakai `Scan` (maks 100 item), cukup untuk skala tugas, tidak untuk skala besar.

## Cleanup

`bash scripts/cleanup_all.sh` menghapus Lambda, Function URL, tabel DynamoDB, alarm, metric filter, dan log group, lalu menampilkan verifikasi (daftar kosong).
