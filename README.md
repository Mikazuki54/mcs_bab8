# 📱 Dokumentasi Utama & Bedah Teknis Aplikasi Servo & RFID (`bab8`)

Dokumentasi ini disusun sebagai panduan pembelajaran menyeluruh untuk memahami aplikasi **Flutter** yang menjadi antarmuka dari dua backend Go (Gin) yang sudah dibuat sebelumnya. Kita akan membedah proyek ini dari nol, menjelaskan alasan di balik setiap baris kode, hingga memahami istilah teknis yang sering membingungkan pemula.

Dokumen ini **khusus membahas folder `lib/`** pada proyek `bab8`. Penjelasan mengenai backend ada di README proyek `testbab6` dan `testbab7`, yang merupakan proyek terpisah di luar folder ini.

---

## 💡 1. Penjelasan Proyek (Overview)

**Aplikasi bab8** adalah aplikasi Flutter yang berfungsi sebagai **remote control** dan **monitor** untuk dua sistem IoT yang sudah dibangun pada bab sebelumnya:

| Backend | Proyek | Port backend | Alamat di kode Flutter sekarang | Database | Yang dikelola |
| :--- | :--- | :--- | :--- | :--- | :--- |
| Card Bridge | `testbab6` | `55000` | `http://127.0.0.1:50000` | `mcsbab6` | Daftar UID kartu RFID |
| Servo Controller | `testbab7` | `50001` | `http://127.0.0.1:55000` | `testbab7` | Status motor servo |

> **Dua alamat di kolom "kode Flutter" belum cocok dengan port backend.** `testbab6/main.go` memakai `:55000`, sedangkan `card_api_services.dart` menembak `:50000`. `testbab7/main.go` memakai `:50001`, sedangkan `servo_api_services.dart` menembak `:55000`. Selama dua baris itu belum disamakan, aplikasi akan menampilkan pesan error koneksi. Bagian 6.3, 6.4, dan 7 menunjukkan baris yang harus diubah.
>
> Angka port bukan aturan tetap. Yang mengikat adalah baris `Run(":55000")` dan `Run(":50001")` di `main.go` masing-masing proyek Go. Kalau kamu mengubah port di sana, ubah juga dua baris URL di `lib/services/`.

Aplikasi ini **tidak menyimpan data sendiri**. Tidak ada SQLite, tidak ada file lokal, tidak ada `shared_preferences`. Semua data tinggal di PostgreSQL milik masing-masing backend, dan Flutter hanya menampilkan serta mengirim perintah lewat HTTP.

### Tujuan Proyek

1. Menampilkan status motor servo saat ini, dan memperbaruinya secara otomatis tanpa perlu menekan tombol refresh.
2. Mengirim perintah untuk mengubah status servo ke nilai 0 atau 1.
3. Menampilkan daftar seluruh UID kartu RFID yang terdaftar di database.
4. Memungkinkan penghapusan satu UID kartu langsung dari layar.
5. Menerapkan pemisahan tanggung jawab (*separation of concerns*) yang rapi: tampilan tidak tahu soal HTTP, dan kode HTTP tidak tahu soal widget.

### Yang Perlu Dipahami Sebelum Membaca

Aplikasi ini memakai dua pola yang mungkin baru:

- **Provider** untuk membagikan satu objek data ke seluruh widget.
- **Stream** untuk menerima data berulang dari server (disebut *polling*).

Keduanya akan dijelaskan bertahap di bagian glosarium dan pada file tempat pola itu dipakai.

---

## 🍴 2. Analogi Sistem: Kantor Pos Digital

Agar lebih mudah membayangkan alur data, bayangkan aplikasi ini sebagai kantor pos:

- **PELANGGAN (User)**: orang yang menekan tombol di layar. Dia tidak peduli bagaimana paket sampai, dia hanya ingin servonya bergerak.
- **PETUGAS LOKET (Widget / `home_page.dart`)**: menerima permintaan pelanggan, menuliskan apa yang diminta, lalu menyerahkannya ke bagian pengiriman. Petugas loket tidak tahu rute jalan yang dilewati paket.
- **KEPALA GUDANG (Provider / `app_provider.dart`)**: satu-satunya orang yang tahu di mana barang disimpan dan kapan harus mengecek ulang stok. Semua petugas loket bertanya ke orang yang sama ini.
- **KURIR (Service / `*_api_services.dart`)**: orang yang benar-benar berangkat ke alamat tujuan. Dialah yang tahu nomor rumah (URL), dan dia tidak peduli isi paketnya untuk apa.
- **FORMULIR STANDAR (Model / `*_model.dart`)**: cetakan baku yang memastikan paket yang datang selalu berbentuk sama, sehingga petugas loket tidak perlu menebak-nebak isinya.
- **KANTOR CABANG (Backend Go)**: menerima paket, mencatat ke buku besar, dan mengirim balasan.
- **BUKU BESAR (PostgreSQL)**: tempat data permanen disimpan.

Alur satu perintah servo, dari sentuhan sampai database:

1. Pelanggan menekan tombol "Set Servo to 1".
2. Petugas loket (`home_page.dart`) memanggil kepala gudang (`AppProvider`).
3. Kepala gudang menyerahkan paket ke kurir (`ServoApiService`).
4. Kurir berangkat ke `http://127.0.0.1:55000/servo/update/1` (alamat yang tertulis di kode sekarang; port backend servo yang benar `50001`).
5. Setelah port disamakan, kantor cabang (`testbab7`) menulis ke buku besar (`PostgreSQL`), lalu membalas `{"StatusServo":1}`.
6. Kepala gudang yang rajin mengecek stok setiap 1 detik akan menemukan nilai baru, dan petugas loket memperbarui tulisan di layar.

**Poin penting:** setelah tombol ditekan, layar **tidak langsung berubah**. Layar berubah setelah pengecekan berkala berikutnya menemukan nilai baru. Ini disengaja: yang ditampilkan selalu kondisi yang benar-benar tersimpan di database, bukan tebakan aplikasi. Kalau perintah gagal, layar tidak akan berbohong seolah berhasil.

---

## 📖 3. Glosarium: Simbol, Sintaks, & Istilah Teknis

Kamus kecil untuk memahami simbol-simbol yang muncul di dalam kode Dart dan Flutter:

| Simbol / Istilah | Nama Teknis | Kegunaan & Penjelasan |
| :--- | :--- | :--- |
| **`=>`** | **Arrow Function** | Bentuk singkat fungsi satu baris. `void main() => runApp(...)` sama dengan `void main() { runApp(...); }`. |
| **`_`** | **Private Identifier** | Garis bawah di depan nama berarti anggota itu **privat**, hanya bisa diakses dari dalam file yang sama. Contoh: `_servoApi`, `_HomePageState`. |
| **`?`** | **Nullable Type** | Menandakan nilai boleh kosong. `ServoStatusModel?` berarti variabel itu bisa berisi objek, atau `null` sebelum data pertama datang. |
| **`!`** | **Null Assertion** | Memaksa Dart menganggap nilai bukan `null`. Kalau ternyata `null`, aplikasi crash dengan `Null check operator used on a null value`. |
| **`final`** | **Final Variable** | Nilai ditetapkan sekali, tidak bisa diganti setelahnya. Pada widget Flutter, semua field **wajib** `final`. |
| **`late`** | **Late Initialization** | Nilai tidak dihitung saat objek dibuat, tetapi saat pertama kali dipakai. Berguna untuk mengakses `context` di dalam `State`. |
| **`const`** | **Compile-time Constant** | Objek dibuat saat kompilasi, bukan saat aplikasi berjalan. Lebih hemat memori, dan Flutter bisa melewati rebuild untuk widget `const`. |
| **`async`** | **Asynchronous Function** | Fungsi yang berjalan tanpa memblokir aplikasi, dan boleh memakai `await`. |
| **`async*`** | **Async Generator** | Fungsi yang menghasilkan **Stream**, dan boleh memakai `yield`. |
| **`await`** | **Await Expression** | Menunggu operasi asinkron selesai sebelum melanjutkan baris berikutnya. |
| **`yield`** | **Yield Statement** | Mengirim satu nilai ke pendengar Stream, lalu berhenti di titik itu sampai pendengar siap menerima lagi. |
| **`Stream<T>`** | **Stream** | Aliran data yang mengirim nilai bertipe `T` berkali-kali. Lawan dari `Future` yang hanya sekali. |
| **`Future<T>`** | **Future** | Janji bahwa suatu nilai bertipe `T` akan tersedia nanti. |
| **`factory`** | **Factory Constructor** | Constructor yang boleh mengembalikan objek yang sudah ada atau menyusun objek lewat logika, bukan sekadar menyalin parameter. |
| **`ChangeNotifier`** | **Change Notifier** | Class bawaan Flutter yang bisa memberi tahu pendengarnya ketika data berubah, lewat `notifyListeners()`. |
| **`Provider`** | **Dependency Injection** | Package yang menaruh satu objek di atas widget tree, sehingga widget mana pun di bawahnya bisa mengambil objek yang sama. |
| **`context`** | **BuildContext** | "Alamat" posisi sebuah widget di dalam pohon widget. Dipakai untuk mencari Provider di atasnya. |
| **`Widget`** | **Widget** | Satuan terkecil tampilan di Flutter. Semua yang terlihat di layar adalah widget. |
| **`Scaffold`** | **Scaffold** | Kerangka halaman standar Material: menyediakan slot AppBar, body, floating button, dan lain-lain. |
| **`snapshot`** | **AsyncSnapshot** | Objek yang dibawa `StreamBuilder`, berisi data terbaru, status koneksi, dan error. |
| **`Dio`** | **Dio** | Package klien HTTP untuk Dart. Mengurus parsing JSON, timeout, dan pesan error. |
| **Polling** | **Polling** | Teknik menanyakan data ke server secara berkala, alih-alih menunggu server mengirim. |
| **JSON** | **JavaScript Object Notation** | Format pertukaran data berbentuk teks, contoh `{"id": 1, "srv_status": 0}`. |
| **UID** | **Unique Identifier** | Nomor unik yang dibaca dari kartu RFID, biasanya berupa teks heksadesimal seperti `A1B2C3D4`. |
| **PWM** | **Pulse Width Modulation** | Sinyal yang menentukan sudut motor servo. Dihasilkan oleh mikrokontroler, bukan oleh aplikasi ini. |

---

## 📁 4. Struktur Direktori Proyek

```text
bab8/
│
├── lib/
│   ├── main.dart                        # Titik masuk aplikasi
│   ├── models/
│   │   ├── card_bridge_model.dart       # Bentuk data kartu RFID
│   │   └── servo_status_model.dart      # Bentuk data status servo
│   ├── provider/
│   │   └── app_provider.dart            # Sumber data tunggal + polling
│   ├── screens/
│   │   └── home_page.dart               # Satu-satunya halaman aplikasi
│   ├── services/
│   │   ├── card_api_services.dart       # HTTP ke testbab6
│   │   └── servo_api_services.dart      # HTTP ke testbab7
│   └── widget/
│       └── custom_servo_button.dart     # Tombol servo yang bisa dipakai ulang
│
├── test/
│   └── widget_test.dart                 # Test bawaan template (belum diperbarui)
│
├── android/                             # Konfigurasi Android
├── web/                                 # Konfigurasi web
├── pubspec.yaml                         # Daftar dependency
└── README.md                            # Dokumen ini
```

**Catatan:** dua backend Go (`testbab6` untuk kartu, `testbab7` untuk servo) adalah **proyek terpisah**, bukan folder di dalam `bab8`. Keduanya dijalankan sendiri-sendiri di terminal lain. Proyek Flutter ini hanya berbicara ke mereka lewat HTTP.

### Pembagian Tanggung Jawab per Lapisan

| Lapisan | Folder | Tahu tentang | Tidak tahu tentang |
| :--- | :--- | :--- | :--- |
| Tampilan | `screens/`, `widget/` | Widget Flutter, warna, tata letak | URL, JSON, HTTP |
| State | `provider/` | Service, jeda polling | Widget, URL |
| Data / HTTP | `services/` | URL, endpoint, JSON | Widget |
| Bentuk data | `models/` | Struktur JSON | HTTP, Widget |

Keuntungan konkretnya:

- Kalau port backend berubah, cukup edit **satu baris** di satu file `services/`.
- Kalau desain tombol berubah, tidak perlu menyentuh kode HTTP sama sekali.
- Kalau bentuk JSON dari backend berubah, hanya `models/` yang ikut berubah, dan compiler akan menunjukkan semua tempat yang perlu disesuaikan.

---

## 🏗 5. Arsitektur & Alur Data

### 5.1 Diagram Lapisan

```
+------------------------------------------------------------------+
|                    TAMPILAN (screens/, widget/)                   |
|  HomePage  --->  StreamBuilder  --->  CustomServoButton           |
+------------------------------------------------------------------+
        |                                        ^
        | panggil method                         | data baru
        v                                        |
+------------------------------------------------------------------+
|                      STATE (provider/)                            |
|  AppProvider: getServoStatus()  getUid()  changeServoStatus()     |
+------------------------------------------------------------------+
        |                                        ^
        | teruskan                               | model
        v                                        |
+------------------------------------------------------------------+
|                      HTTP (services/)                             |
|  ServoApiService  --->  Dio  --->  http://127.0.0.1:55000         |
|  CardApiService   --->  Dio  --->  http://127.0.0.1:50000         |
+------------------------------------------------------------------+
        |                                        ^
        | JSON request                           | JSON response
        v                                        |
+------------------------------------------------------------------+
|                  BACKEND (testbab6, testbab7)                     |
|  Gin Router -> Controller -> Repository -> PostgreSQL             |
+------------------------------------------------------------------+
```

### 5.2 Alur Membaca Status Servo (setiap 1 detik)

```
AppProvider.getServoStatus()
    -> while(true):
         -> ServoApiService.getServoStatus()
             -> Dio GET /servo/status
             -> ServoStatusModel.fromJson(response.data)
         -> yield model
             -> StreamBuilder menerima snapshot.hasData == true
             -> Text("Servo Status: ${snapshot.data!.result.first.srvStatus}")
         -> Future.delayed(1 detik)
```

### 5.3 Alur Mengubah Status Servo (saat tombol ditekan)

```
User tap tombol kanan
    -> CustomServoButton.onTapRightButton
        -> AppProvider.changeServoStatus(status: "1")
            -> ServoApiService.writeServoStatus(status: "1")
                -> Dio PUT /servo/update/1
                    -> Gin: UpdateStatus -> UPDATE servo SET ... = 1
                    -> Response {"StatusServo":1}
    (layar belum berubah)
    -> maksimal 1 detik kemudian, polling 5.2 berjalan
        -> layar menampilkan "Servo Status: 1"
```

### 5.4 Alur Menghapus Kartu

```
User tap ikon sampah pada baris kartu
    -> IconButton.onPressed
        -> AppProvider.deleteUid(uid: "A1B2C3D4")
            -> CardApiService.deleteCard(idCard: "A1B2C3D4")
                -> Dio DELETE /card/delete/A1B2C3D4
                    -> Gin: DeleteCard -> DELETE FROM card WHERE id = $1
                    -> Response {"message":"Data Berhasil Dihapus","id":"A1B2C3D4"}
    (baris masih terlihat)
    -> maksimal 2 detik kemudian, polling getUid() menarik daftar baru
        -> baris hilang dari layar
```

### 5.5 Kenapa Ada Dua Interval Berbeda?

| Data | Interval | Alasan |
| :--- | :--- | :--- |
| Status servo | 1 detik | Perintah servo harus terasa responsif. User menekan tombol dan ingin segera melihat hasilnya. |
| Daftar kartu | 2 detik | Kartu baru ditempel butuh waktu beberapa detik untuk diproses reader. Menanyakan lebih sering hanya membebani server tanpa manfaat. |

Interval ini diatur di `lib/provider/app_provider.dart`, bukan di halaman. Jadi kalau ingin mengubah frekuensi, cukup ubah satu angka di satu tempat.

---

## 🔍 6. Bedah Tuntas Kode (File demi File)

Bagian ini membahas setiap file secara berurutan, mengikuti arah data: dari bentuk data, ke pengiriman, ke pengelola, ke tampilan, dan terakhir titik masuk aplikasi.

Urutannya:

| No | File | Peran |
| :--- | :--- | :--- |
| 6.1 | `models/servo_status_model.dart` | Bentuk data servo |
| 6.2 | `models/card_bridge_model.dart` | Bentuk data kartu |
| 6.3 | `services/servo_api_services.dart` | HTTP ke backend servo |
| 6.4 | `services/card_api_services.dart` | HTTP ke backend kartu |
| 6.5 | `provider/app_provider.dart` | Pengelola data + polling |
| 6.6 | `widget/custom_servo_button.dart` | Tombol yang bisa dipakai ulang |
| 6.7 | `screens/home_page.dart` | Halaman utama |
| 6.8 | `main.dart` | Titik masuk aplikasi |
| 6.9 | `pubspec.yaml` | Daftar dependency |
| 6.10 | `test/widget_test.dart` | Test bawaan template |

---

### 6.1. `models/servo_status_model.dart` (Cetak Biru Data Servo)

**Tugas**: mendefinisikan bentuk data balasan `GET /servo/status`, dan menyediakan cara mengubah JSON menjadi objek Dart yang bisa dibaca dengan titik (`.`) alih-alih tanda kurung siku (`["..."]`).

#### KODE:
```dart
import 'dart:convert';

ServoStatusModel getServoStatusModelFromJson(String str) =>
    ServoStatusModel.fromJson(json.decode(str));

String getServoStatusModelToJson(ServoStatusModel data) =>
    json.encode(data.toJson());

class ServoStatusModel {
  List<Result> result;

  ServoStatusModel({required this.result});

  factory ServoStatusModel.fromJson(Map<String, dynamic> json) =>
      ServoStatusModel(
        result: List<Result>.from(
          json["result"].map((x) => Result.fromJson(x)),
        ),
      );

  Map<String, dynamic> toJson() => {
    "result": List<dynamic>.from(result.map((x) => x.toJson())),
  };
}

class Result {
  int id;
  int srvStatus;

  Result({required this.id, required this.srvStatus});

  factory Result.fromJson(Map<String, dynamic> json) =>
      Result(id: json["id"], srvStatus: json["srv_status"]);

  Map<String, dynamic> toJson() => {"id": id, "srv_status": srvStatus};
}
```

#### Bentuk JSON yang Diharapkan

```json
{
  "result": [
    { "id": 1, "srv_status": 0 }
  ]
}
```

#### PENJELASAN MENDETAIL:

**1. Kenapa bentuk datanya berlapis dua (`ServoStatusModel` dan `Result`)**

Backend membalas dengan sebuah objek pembungkus yang punya satu field bernama `result`, dan `result` itu berisi **array**. Array dipakai karena tabel `servo` bisa berisi lebih dari satu baris (misalnya nanti ada beberapa servo: pintu, jendela, laci). Jadi:

- `ServoStatusModel` mewakili seluruh balasan (pembungkus).
- `Result` mewakili **satu baris** servo.

Struktur ini mengikuti persis bentuk JSON-nya. Kalau kamu menggabungkannya menjadi satu class, parsing akan jadi berbelit dan sulit dikembangkan saat servo bertambah.

**2. `class ServoStatusModel`**

- **`class`**: cetak biru untuk membuat objek. Nama diawali huruf kapital (PascalCase) sesuai konvensi Dart.
- Class ini bersifat *public* (bisa di-import dari file lain) karena tanpa garis bawah di depan.

**3. `List<Result> result;`**

- **`List<Result>`**: tipe data berupa daftar (array) yang setiap isinya bertipe `Result`.
- **`result`**: nama field, harus sama dengan kunci di JSON.
- Perhatikan bahwa field ini **tidak** memakai `?`, artinya nilainya tidak boleh `null`. Backend sudah diatur agar mengembalikan `[]` ketika tabel kosong, jadi asumsi ini aman.

**4. `ServoStatusModel({required this.result});`**

- Ini **constructor utama**. Constructor adalah fungsi khusus yang dijalankan saat objek dibuat.
- **`{ ... }`**: artinya *named parameter*, pemanggil wajib menulis nama parameternya: `ServoStatusModel(result: [...])`.
- **`required`**: kalau parameter ini tidak diisi, kode **tidak akan bisa dikompilasi**. Ini jauh lebih aman daripada error baru ketahuan saat aplikasi berjalan.
- **`this.result`**: bentuk singkat dari `result: result`. Field langsung diisi dari parameter dengan nama yang sama, tanpa menulis dua kali.

**5. `factory ServoStatusModel.fromJson(Map<String, dynamic> json) => ...`**

- **`factory`**: menandai constructor khusus yang **tidak selalu** membuat objek baru dari parameter. Dia boleh menyusun objek lewat logika sendiri. Di sini dipakai untuk menerjemahkan `Map` menjadi objek.
- **`fromJson`**: nama konvensi yang sudah jadi standar di komunitas Dart. Kalau orang lain membaca kode ini, dia langsung tahu fungsinya.
- **`Map<String, dynamic> json`**:
  - `Map` adalah struktur kunci-nilai, seperti kamus.
  - `<String, dynamic>` berarti kuncinya selalu teks (`"result"`, `"id"`, `"srv_status"`), sedangkan nilainya `dynamic` (bisa angka, teks, list, atau apa saja). `dynamic` dipakai karena JSON tidak memberi tahu tipe sebelumnya.
- **`=>`**: bentuk singkat, isi fungsi ada di sebelah kanan.

**6. `result: List<Result>.from(json["result"].map((x) => Result.fromJson(x)))`**

Ini bagian paling padat, mari diurai:

| Potongan | Arti |
| :--- | :--- |
| `json["result"]` | Array mentah dari JSON |
| `.map((x) => Result.fromJson(x))` | Mengubah setiap `Map` mentah menjadi objek `Result` |
| `List<Result>.from(...)` | Menyalin hasil `map` menjadi `List<Result>` dengan tipe yang benar |

`json["result"].map(...)` saja menghasilkan `Iterable<dynamic>`, bukan `List<Result>`. Karena field `result` bertipe `List<Result>`, hasilnya harus dikonversi. `List<Result>.from(...)` melakukan konversi itu sekaligus menyalin isinya.

Bentuk yang setara, tetapi lebih panjang:

```dart
List<Result> hasil = [];
for (var x in json["result"]) {
  hasil.add(Result.fromJson(x));
}
ServoStatusModel(result: hasil)
```

Keduanya benar. Kode saat ini memakai `List<Result>.from(...)` karena itu yang dihasilkan generator (QuickType).

**7. `class Result`**

- Nama `Result` mengikuti kode generator (kemungkinan dari QuickType). Nama yang lebih deskriptif adalah `ServoRow`, tetapi nama ini dipertahankan karena struktur kode yang sudah ada tidak boleh diubah.
- **Peringatan**: `card_bridge_model.dart` juga punya class bernama `Result`. Selama keduanya tidak di-import bersamaan di satu file tanpa alias, tidak ada konflik. Di proyek ini, tidak ada file yang meng-import keduanya sekaligus.

**8. `int id; int srvStatus;`**

| JSON | Dart | Kenapa |
| :--- | :--- | :--- |
| `"id"` | `int id` | Kolom `id` di PostgreSQL bertipe `INTEGER` |
| `"srv_status"` | `int srvStatus` | Kolom `srv_status` juga `INTEGER` |

Perhatikan perbedaan gaya penamaan:

- **JSON memakai `snake_case`** (`srv_status`) karena itu konvensi umum di API dan langsung cocok dengan nama kolom database.
- **Dart memakai `camelCase`** (`srvStatus`) karena itu konvensi bahasa Dart.

Penerjemahan terjadi di dalam `fromJson`. Kalau kamu salah menulis, misalnya `Result(id: json["id"], srvStatus: json["srvStatus"])`, maka hasilnya `null` dan Dart akan melempar error tipe saat runtime. **Nama kunci harus persis sama dengan JSON**, termasuk garis bawahnya.

**9. `Result({required this.id, required this.srvStatus});`**

Constructor untuk membuat satu baris servo secara manual. Berguna kalau nanti kamu ingin membuat data contoh untuk pengujian tanpa memanggil server.

**10. Bagian generator dan `toJson` yang masih ada**

| Bagian | Dipakai aplikasi? | Keterangan |
| :--- | :--- | :--- |
| `import 'dart:convert';` | Tidak langsung | Hanya dibutuhkan oleh dua fungsi generator di bawahnya |
| `getServoStatusModelFromJson(String str)` | Tidak | `Dio` sudah melakukan `jsonDecode` sebelum data sampai ke `fromJson` |
| `getServoStatusModelToJson(ServoStatusModel data)` | Tidak | Aplikasi tidak pernah mengirim objek servo sebagai teks JSON |
| `Map<String, dynamic> toJson()` | Tidak | Hanya dipanggil oleh `getServoStatusModelToJson` |

Keempatnya adalah sisa generator kode (QuickType). Menghapusnya memotong hampir setengah isi file tanpa mengubah perilaku aplikasi sama sekali. README ini mendokumentasikan kode apa adanya: bagian itu masih ada, tetapi tidak pernah dipanggil oleh kode aplikasi. Kalau nanti kamu perlu mengirim data servo dalam bentuk teks JSON, fungsi-fungsi itu sudah siap dipakai.

**11. Apa yang terjadi kalau JSON tidak sesuai**

| Kondisi JSON | Akibat |
| :--- | :--- |
| `{"result": []}` | Aman. `result` menjadi list kosong, dan `home_page.dart` menampilkan `Servo status: no data` |
| `{"result": null}` | Error `type 'Null' is not a subtype of type 'List<dynamic>'` |
| `{"result": [{"id": 1}]}` | Error, karena `srv_status` tidak ada dan `srvStatus` bertipe `int` yang tidak boleh `null` |
| `{"result": [{"id": "1", "srv_status": 0}]}` | Error, karena `id` dikirim sebagai teks padahal diminta `int` |

Tiga kegagalan di atas akan tertangkap oleh `StreamBuilder` sebagai `snapshot.hasError`, dan layar menampilkan teks yang diawali `[ERROR]: Failed to get servo status:` beserta isi error aslinya. Baris `[]` bukan kegagalan; ia menampilkan `Servo status: no data`.

**12. Kalau kamu ingin tipe lebih longgar**

Kalau backend kadang mengirim angka sebagai teks, `int` yang ketat akan gagal. Solusinya memakai parsing manual:

```dart
factory Result.fromJson(Map<String, dynamic> json) => Result(
      id: int.parse(json["id"].toString()),
      srvStatus: int.tryParse(json["srv_status"].toString()) ?? 0,
    );
```

Dengan cara ini, `"1"` (teks) tetap bisa dibaca sebagai `1` (angka). Saya tidak memakainya di proyek ini karena backend Go sudah pasti mengirim `int` murni, dan `int parse` manual menyembunyikan kesalahan yang seharusnya terlihat.

---

### 6.2. `models/card_bridge_model.dart` (Cetak Biru Data Kartu)

**Tugas**: mendefinisikan bentuk data balasan `GET /cards`, yaitu daftar UID kartu RFID.

#### KODE:
```dart
import 'dart:convert';

CardBridgeModel cardBridgeModelFromJson(String str) =>
    CardBridgeModel.fromJson(json.decode(str));

String cardBridgeModelToJson(CardBridgeModel data) =>
    json.encode(data.toJson());

class CardBridgeModel {
  List<Result> result;

  CardBridgeModel({required this.result});

  factory CardBridgeModel.fromJson(Map<String, dynamic> json) =>
      CardBridgeModel(
        result: List<Result>.from(
          json["result"].map((x) => Result.fromJson(x)),
        ),
      );

  Map<String, dynamic> toJson() => {
    "result": List<dynamic>.from(result.map((x) => x.toJson())),
  };
}

class Result {
  String id;

  Result({required this.id});

  factory Result.fromJson(Map<String, dynamic> json) => Result(id: json["id"]);

  Map<String, dynamic> toJson() => {"id": id};
}
```

#### Bentuk JSON yang Diharapkan

```json
{
  "result": [
    { "id": "A1B2C3D4" },
    { "id": "E5F6G7H8" }
  ]
}
```

#### PENJELASAN MENDETAIL:

**1. Polanya identik dengan model servo**

`CardBridgeModel` juga punya satu field `result` berisi array, dan `Result` mewakili satu baris. Alasannya sama: satu endpoint mengembalikan banyak kartu, dan backend membungkusnya dalam `{"result": [...]}`.

Bedanya hanya pada isi `Result`.

**2. `String id;` bukan `int id`**

Ini perbedaan paling penting, dan sering menjadi sumber bug.

| Aspek | Servo | Kartu |
| :--- | :--- | :--- |
| Tipe `id` | `int` | `String` |
| Contoh nilai | `1` | `"A1B2C3D4"` |
| Alasan | Kolom database `INTEGER PRIMARY KEY` | UID RFID berupa teks heksadesimal |
| Kolom database | `id INTEGER` | `id varchar(20)` |

UID kartu RFID **bukan angka**. Isinya kombinasi huruf dan angka dari 4 sampai 7 byte yang dibaca reader, ditulis dalam basis 16. Karena itu tipe yang benar adalah `String`, dan kolom di PostgreSQL juga `varchar(20)`.

Kalau kamu mengubahnya menjadi `int`, parsing akan gagal dengan:

```
type 'String' is not a subtype of type 'int'
```

**3. `factory Result.fromJson(Map<String, dynamic> json) => Result(id: json["id"]);`**

Ini satu-satunya pemetaan yang dibutuhkan: ambil nilai `"id"` dari JSON dan masukkan ke field `id`. Tidak ada nama yang perlu diterjemahkan karena `id` di JSON dan `id` di Dart kebetulan sama.

Bentuk panjangnya:

```dart
factory Result.fromJson(Map<String, dynamic> json) {
  return Result(id: json["id"]);
}
```

**4. Kenapa `result` tidak boleh `null`**

`HomePage` langsung membaca `snapshot.data!.result` dan mengulanginya. Kalau backend mengembalikan `{"result": null}`, aplikasi akan error.

Perbaikan untuk hal ini **tidak** dilakukan di Flutter, melainkan di backend Go. Bentuk yang disarankan:

```go
result = []entities.Card{} // list kosong, bukan nil
rows, err := db.Query("SELECT id FROM card")
```

Di Go, `var result []entities.Card` yang tidak pernah diisi bernilai `nil`, dan `encoding/json` menerjemahkan `nil` menjadi `null`. Dengan menginisialisasinya sebagai slice kosong, hasilnya menjadi `[]`. Ini contoh yang baik tentang prinsip **perbaiki di sumbernya**: kalau setiap klien harus menambal `null`, kamu akan menambal di setiap klien, selamanya.

**5. Konsekuensi UID yang tidak valid**

Model ini tidak memeriksa format UID. Kalau database berisi entri aneh seperti `:300`, `:1000`, atau `:14000` (yang memang ada di database proyek ini), aplikasi akan menampilkannya apa adanya sebagai baris biasa.

Validasi sebaiknya dilakukan di backend saat `POST /card/input/:id`, misalnya dengan regex `^[0-9A-Fa-f]{8}$`. Dengan begitu, semua klien (Flutter, Postman, alat uji lain) ikut terlindungi tanpa perlu menulis aturan yang sama berulang kali.

**6. `toJson()` ada, tetapi tidak dipakai**

Sama seperti model servo: aplikasi hanya menerima data kartu, tidak pernah mengirim balik. Perintah hapus hanya mengirim UID sebagai bagian dari URL, bukan sebagai body JSON. `toJson()` dan dua fungsi generator di atasnya tetap ada di file karena merupakan sisa generator, tetapi tidak ada pemanggilnya dari kode aplikasi.

**7. Kalau nanti butuh mendaftarkan kartu dari aplikasi**

Model ini sudah siap dipakai, karena `POST /card/input/:id` membalas `{"id":"..."}` yang bentuknya sama dengan satu elemen `Result`. Kamu hanya perlu menambah method di service, tidak perlu mengubah model.

---

### 6.3. `services/servo_api_services.dart` (Kurir ke Backend Servo)

**Tugas**: satu-satunya file yang tahu alamat dan bentuk endpoint servo. Kalau port atau path berubah, hanya file ini yang disentuh.

#### KODE:
```dart
import 'package:bab8/models/servo_status_model.dart';

import 'package:dio/dio.dart';

class ServoApiService {
  final dio = Dio();
  final servoControllerUrl = "http://127.0.0.1:55000";

  Future<ServoStatusModel> getServoStatus() async {
    final response = await dio.get("$servoControllerUrl/servo/status");
    return ServoStatusModel.fromJson(response.data);
  }
  Future writeServoStatus({required String status}) async =>
      (await dio.put("$servoControllerUrl/servo/update/$status")).data;
}
```

#### PENJELASAN MENDETAIL:

**1. `import 'package:bab8/models/servo_status_model.dart';`**

- **`package:bab8/...`**: alamat absolut di dalam proyek. Awalan `bab8` berasal dari baris `name: bab8` di `pubspec.yaml`.
- Kenapa tidak `import '../models/servo_status_model.dart';`? Path relatif juga bisa, tetapi path absolut lebih aman: kalau file dipindah ke folder lain, import tidak ikut rusak. Selain itu, IDE bisa menyarankan import otomatis dengan bentuk `package:`.

**2. `import 'package:dio/dio.dart';`**

Mengimpor package `dio`, klien HTTP yang dideklarasikan di `pubspec.yaml` sebagai `dio: ^5.11.1`.

**Kenapa `Dio` dan bukan package `http` bawaan?** `http` juga bisa, tetapi `Dio`:

- Otomatis mengubah respons JSON menjadi `Map`/`List`, jadi tidak perlu `jsonDecode` manual.
- Memberi pesan error yang lebih jelas (`DioException` dengan tipe: timeout, connection error, bad response).
- Mendukung interceptor, timeout, dan pembatalan request, yang akan berguna kalau aplikasi ini berkembang.

**3. `class ServoApiService`**

Class tanpa state yang berubah. Setiap method-nya adalah operasi mandiri. Tidak ada constructor khusus, jadi Dart memakai constructor bawaan tanpa parameter.

**4. `final dio = Dio();`**

- Membuat satu instance klien HTTP.
- **`final`** karena tidak perlu diganti setelah dibuat.
- Instance ini dimiliki oleh satu objek `ServoApiService`. Karena `AppProvider` membuat service **sekali** dan menyimpannya sebagai field, instance `Dio` juga hanya satu selama aplikasi hidup.

**Kesalahan yang pernah ada**: versi lama memanggil `ServoApiService()` di setiap method, sehingga objek service dan `Dio` baru dibuat setiap kali polling berjalan. Tidak menyebabkan crash, tetapi boros dan menyulitkan ketika nanti `Dio` diberi header atau timeout, karena setiap instance harus dikonfigurasi ulang.

**5. `final servoControllerUrl = "http://127.0.0.1:55000";`**

- **Basis URL** backend servo. Dipisah dari path supaya mudah diganti.
- **`127.0.0.1`** sama dengan `localhost`: alamat mesin tempat aplikasi berjalan. Untuk HP fisik, ganti dengan IP LAN PC (lihat poin 13).
- Tidak ada komentar di baris ini pada kode sekarang. Kalau kamu menyalin contoh dari internet, biasanya ada komentar pengingat untuk menyesuaikan IP dan port; di sini komentar itu tidak ikut tersalin.

**Port `55000` di baris ini belum cocok dengan backend servo.** `testbab7/main.go` memakai `:50001`, sedangkan `testbab6` (backend kartu) memakai `:55000`. Jadi angka ini menunjuk ke server yang salah. Ubah menjadi:

```dart
final servoControllerUrl = "http://127.0.0.1:50001";
```

Yang menentukan port adalah baris `Run(":50001")` di `main.go` proyek `testbab7`. Flutter dan Go tidak saling memberi tahu; satu-satunya penghubung adalah angka yang kamu tulis di dua tempat itu.

**Kenapa `http://` dan bukan `https://`?**

Backend Gin dijalankan dengan `routers.StartServer().Run(":50001")`. `Run` tanpa sertifikat berarti server melayani **HTTP biasa**, bukan HTTPS. Kalau aplikasi menembak `https://localhost:50001`, koneksi akan gagal pada tahap *TLS handshake* dengan pesan seperti:

```
HandshakeException: Handshake error in client (OS Error: WRONG_VERSION_NUMBER)
```

Versi lama file ini memakai `https://` dan inilah salah satu penyebab aplikasi tidak bisa menampilkan data.

**6. `Future<ServoStatusModel> getServoStatus() async { ... }`**

- **`Future<ServoStatusModel>`**: hasil akhirnya adalah objek `ServoStatusModel`, tetapi baru tersedia nanti.
- Tipe yang eksplisit (bukan `dynamic`) membuat compiler bisa menangkap kesalahan. Kalau kamu salah mengembalikan tipe, kode tidak akan dikompilasi.
- **`async`**: menandai fungsi berisi operasi asinkron, sehingga boleh memakai `await`.

**7. `final response = await dio.get("$servoControllerUrl/servo/status");`**

| Potongan | Arti |
| :--- | :--- |
| `await` | Tunggu sampai request selesai. Selama menunggu, UI tetap responsif |
| `dio.get(...)` | Mengirim HTTP GET |
| `"$servoControllerUrl/servo/status"` | *String interpolation*: menggabungkan variabel dengan teks. Hasilnya `http://127.0.0.1:55000/servo/status` (port backend servo yang benar `50001`) |
| `response` | Objek `Response` dari Dio, berisi `statusCode`, `data`, `headers` |

Kalau server mati, `await` ini akan **melempar exception**, bukan mengembalikan nilai kosong. Exception itulah yang naik ke stream dan akhirnya ditangkap `snapshot.hasError`.

**8. `return ServoStatusModel.fromJson(response.data);`**

- **`response.data`**: isi respons. Karena Dio mendeteksi `Content-Type: application/json`, `data` sudah berupa `Map<String, dynamic>`, bukan teks mentah.
- `fromJson` mengubah `Map` itu menjadi objek Dart.

Perhatikan: tidak ada `jsonDecode`. Itu sudah diurus Dio. Kalau kamu memakai package `http` biasa, langkahnya harus `jsonDecode(response.body)` lebih dulu.

**9. `Future writeServoStatus({required String status}) async => (await dio.put(...)).data;`**

Ini method yang paling padat, mari diurai dari dalam ke luar:

| Lapisan | Isi | Arti |
| :--- | :--- | :--- |
| Paling dalam | `"$servoControllerUrl/servo/update/$status"` | Membentuk URL, misal `http://127.0.0.1:55000/servo/update/1` |
| | `dio.put(...)` | Mengirim HTTP PUT |
| | `await ...` | Menunggu selesai |
| | `(await ...).data` | Mengambil isi respons saja |
| Terluar | `Future ... async =>` | Fungsi asinkron satu baris yang mengembalikan isi respons |

**Kenapa status ditempel di URL, bukan dikirim sebagai body JSON?**

Karena route Go-nya memang begitu:

```go
routers.PUT("/servo/update/:srv_status", controllers.UpdateStatus)
```

`:srv_status` adalah *path parameter*, diambil controller dengan `c.Param("srv_status")`. Kalau kamu mengirim body `{"status": 1}`, controller tidak akan membacanya.

**Kenapa tipe kembaliannya `Future` tanpa parameter tipe?**

Karena nilainya tidak dipakai. `AppProvider.changeServoStatus` juga mengembalikan `Future` tanpa tipe. Kalau kamu ingin lebih rapi, bisa ditulis `Future<dynamic>` atau `Future<String>`, tetapi `Future` saja sudah sah dan lebih ringkas.

**10. Kenapa `try/catch` dihapus**

Versi lama berisi:

```dart
try {
  final response = await dio.get("$servoControllerUrl/servo/status");
  return ServoStatusModel.fromJson(response.data);
} catch (e) {
  rethrow;
}
```

Blok ini menangkap error, lalu **melemparnya kembali tanpa diubah**. Hasil akhirnya persis sama dengan tidak memakai `try/catch` sama sekali, hanya menambah tiga baris dan satu variabel.

Kalau tujuanmu adalah menambahkan informasi, itu baru berguna:

```dart
} catch (e) {
  rethrow;  // tidak berguna: error yang sama
}
```

versus

```dart
} on DioException catch (e) {
  throw Exception("Gagal menghubungi server servo: ${e.message}");
}
```

Versi kedua mengubah pesan, jadi ada gunanya. Karena proyek ini tidak butuh pesan kustom, blok itu dihapus.

**11. Tabel ringkas endpoint yang dipakai**

| Method di kode | HTTP | URL lengkap | Dipakai oleh |
| :--- | :--- | :--- | :--- |
| `getServoStatus()` | GET | `http://127.0.0.1:55000/servo/status` | Polling setiap 1 detik |
| `writeServoStatus(status:)` | PUT | `http://127.0.0.1:55000/servo/update/{status}` | Tombol kiri dan kanan |

Alamat di tabel ini adalah isi kode sekarang. Backend servo yang benar berjalan di `:50001`, jadi ganti `55000` menjadi `50001` sebelum menjalankan aplikasi.

**12. Cara menguji file ini tanpa Flutter**

Kalau aplikasi menampilkan error, uji backend dulu dengan `curl`:

```bash
curl http://127.0.0.1:55000/servo/status
```

Kalau ini menghasilkan JSON, berarti masalahnya ada di Flutter (URL salah, atau server belum dijalankan ulang setelah diubah). Kalau gagal, masalahnya di backend. Ingat: backend servo yang benar ada di `:50001`, jadi `curl` ke `:55000` hanya berhasil kalau kamu sudah memindahkan port backend ke sana.

**13. Cara mengganti alamat untuk perangkat fisik**

| Tempat aplikasi berjalan | Alamat yang benar |
| :--- | :--- |
| Chrome / Edge | `http://127.0.0.1:55000` |
| Windows desktop | `http://127.0.0.1:55000` |
| Emulator Android | `http://10.0.2.2:55000` |
| HP Android fisik | `http://192.168.1.50:55000` (IP LAN PC) |
| Emulator iOS | `http://127.0.0.1:55000` |

Alasan `10.0.2.2`: di dalam emulator Android, `localhost` menunjuk ke emulator itu sendiri, bukan ke PC yang menjalankan emulator. `10.0.2.2` adalah alamat khusus yang disediakan emulator untuk menunjuk ke PC host.

---

### 6.4. `services/card_api_services.dart` (Kurir ke Backend Kartu)

**Tugas**: sama seperti service servo, tetapi untuk backend kartu RFID yang berjalan di port berbeda.

#### KODE:
```dart
import 'package:bab8/models/card_bridge_model.dart';
import 'package:dio/dio.dart';

class CardApiService {
  final dio = Dio();
  final cardControllerUrl = "http://127.0.0.1:50000";

  Future<CardBridgeModel> getUid() async {
    final response = await dio.get("$cardControllerUrl/cards");
    return CardBridgeModel.fromJson(response.data);
  }
  Future deleteCard({required String idCard}) async =>
      (await dio.delete("$cardControllerUrl/card/delete/$idCard")).data;
}
```

#### PENJELASAN MENDETAIL:

**1. Struktur yang sengaja dibuat sama dengan service servo**

Kedua file service dibangun dengan pola yang identik: satu instance `Dio`, satu basis URL, satu method per endpoint. Keseragaman ini penting karena:

- Mudah dibaca: kalau kamu paham satu, kamu paham keduanya.
- Mudah ditambah: endpoint baru cukup menyalin pola.
- Mudah diperbaiki: bug pada pola `await`/parsing bisa diperbaiki di kedua file dengan cara yang sama.

**2. `final cardControllerUrl = "http://127.0.0.1:50000";`**

| Backend | Port backend | Port di kode Flutter | Cocok? |
| :--- | :--- | :--- | :--- |
| `testbab6` (kartu) | `55000` | `50000` | Belum |
| `testbab7` (servo) | `50001` | `55000` (di service servo) | Belum |

**Kenapa port HTTP wajib berbeda?** Karena satu port hanya bisa dipakai satu proses pada satu waktu. Kalau dua server mencoba `:50001` bersamaan, yang kedua akan gagal start:

```
listen tcp :50001: bind: Only one usage of each socket address (protocol/network address/port) is normally permitted.
```

**Kenapa port PostgreSQL (5432) boleh sama?** Karena yang memiliki port adalah **server** PostgreSQL, bukan database-nya. Satu server Postgres melayani banyak database sekaligus; database dipilih lewat parameter `dbname`, bukan lewat port.

**Catatan tentang angka `50000`:** kode Flutter sekarang memakai `50000`, sedangkan `testbab6/main.go` memakai `:55000`. Yang mengikat adalah kode Go-nya, bukan dokumentasi. Ganti baris di `card_api_services.dart` menjadi `http://127.0.0.1:55000` agar aplikasi bisa membaca daftar kartu.

**3. `import 'package:bab8/models/card_bridge_model.dart';`**

Mengimpor model yang tepat. **Kesalahan umum**: tertukar dengan `servo_status_model.dart`. Kalau salah import, compiler akan protes karena tipe `CardBridgeModel` tidak dikenal.

**4. `Future<CardBridgeModel> getUid() async { ... }`**

| Potongan | Arti |
| :--- | :--- |
| `Future<CardBridgeModel>` | Hasil akhirnya model kartu |
| `getUid()` | Nama method, mengikuti nama field di database |
| `dio.get("$cardControllerUrl/cards")` | GET ke `http://127.0.0.1:50000/cards` |
| `CardBridgeModel.fromJson(response.data)` | Ubah `Map` menjadi objek |

**Kenapa path-nya `/cards` (jamak) padahal isinya daftar?** Karena route Go-nya memang `/cards`:

```go
router.GET("/cards", controllers.GetCards)
```

**5. `Future deleteCard({required String idCard}) async => (await dio.delete(".../$idCard")).data;`**

| Potongan | Arti |
| :--- | :--- |
| `{required String idCard}` | Named parameter wajib |
| `dio.delete(...)` | Mengirim HTTP DELETE |
| `"$cardControllerUrl/card/delete/$idCard"` | Path parameter, sesuai route Go `/card/delete/:id` |
| `(await ...).data` | Isi respons, misalnya `{"message":"...","id":"..."}` |

**Kenapa nama parameternya `idCard`, bukan `uid`?** Mengikuti nama parameter di repository Go (`idCard`). Yang penting konsisten di dalam satu lapisan. `AppProvider` menerjemahkannya: parameter publiknya bernama `uid`, lalu memanggil service dengan `idCard:`.

**6. Tabel ringkas endpoint yang dipakai**

| Method di kode | HTTP | URL lengkap | Dipakai oleh |
| :--- | :--- | :--- | :--- |
| `getUid()` | GET | `http://127.0.0.1:50000/cards` | Polling setiap 2 detik |
| `deleteCard(idCard:)` | DELETE | `http://127.0.0.1:50000/card/delete/{uid}` | Ikon sampah di tiap baris |

Sama seperti service servo, alamat di tabel ini adalah isi kode sekarang. Backend kartu berjalan di `:55000`, jadi ganti `50000` menjadi `55000` sebelum menjalankan aplikasi.

**7. Endpoint yang TIDAK ada di file ini**

| Endpoint | Kenapa tidak ada |
| :--- | :--- |
| `POST /card/input/:id` | Aplikasi belum punya form pendaftaran kartu. Pendaftaran dilakukan hardware reader RFID atau manual lewat Postman |

Kalau nanti butuh menambah kartu dari aplikasi, cukup tambah satu method:

```dart
Future insertCard({required String idCard}) async =>
    (await dio.post("$cardControllerUrl/card/input/$idCard")).data;
```

Tidak ada perubahan lain yang diperlukan: route Go sudah tersedia, dan model balasannya sama.

**8. Konsekuensi bila backend mengembalikan error**

Kalau `DELETE` gagal (misalnya server mati), exception akan naik ke `AppProvider.deleteUid`, lalu ke `onPressed`. Karena `onPressed` tidak memakai `await` dan tidak menangkap error, kegagalan itu **tidak terlihat oleh user**: kartu tetap di daftar, tanpa pesan apa pun.

Kalau kamu ingin memberi umpan balik, tambahkan penanganan di halaman:

```dart
onPressed: () async {
  try {
    await appProvider.deleteUid(uid: cards[index].id);
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text("Gagal menghapus: $e")));
    }
  }
},
```

Perhatikan `context.mounted`: setelah `await`, widget bisa saja sudah tidak ada di layar, dan memakai `context` yang sudah dibuang akan error. Pengecekan ini wajib.

---
### 6.5. `provider/app_provider.dart` (Kepala Gudang / Pusat Data)

**Tugas**: menjadi satu-satunya tempat yang mengelola data servo dan kartu. Semua tempat yang butuh data mengambil dari sini, dan semua aksi (ubah servo, hapus kartu) lewat sini juga.

#### KODE:
```dart
import 'package:bab8/models/card_bridge_model.dart';
import 'package:bab8/models/servo_status_model.dart';
import 'package:bab8/services/card_api_services.dart';
import 'package:bab8/services/servo_api_services.dart';
import 'package:flutter/material.dart';

class AppProvider extends ChangeNotifier {
  final _servoApi = ServoApiService();
  final _cardApi = CardApiService();
  ServoStatusModel? servoStatusModel;
  CardBridgeModel? cardBridgeModel;
  String textLeftButton = "Set Servo to 0";
  String textRightButton = "Set Servo to 1";
  Color colorLeftButton = const Color(0xffFF6500);
  Color colorRightButton = const Color(0xff1E3E62);

  Stream<ServoStatusModel> getServoStatus() async* {
    while (true) {
      yield servoStatusModel = await _servoApi.getServoStatus();
      await Future.delayed(const Duration(seconds: 1));
    }
  }

  Future changeServoStatus({required String status}) =>
      _servoApi.writeServoStatus(status: status);

  Stream<CardBridgeModel> getUid() async* {
    while (true) {
      yield cardBridgeModel = await _cardApi.getUid();
      await Future.delayed(const Duration(seconds: 2));
    }
  }

  Future deleteUid({required String uid}) => _cardApi.deleteCard(idCard: uid);
}
```

#### PENJELASAN MENDETAIL:

##### Bagian A: Deklarasi class dan field

**1. `import 'package:flutter/material.dart';`**

Diperlukan karena file ini memakai tipe `Color`. Tanpa import ini, `Color` tidak dikenal.

**Kenapa `material.dart` dan bukan `dart:ui`?** `Color` sebenarnya berasal dari `dart:ui`, tetapi `material.dart` sudah meng-export-nya. Karena file ini bagian dari aplikasi Material, mengimpor `material.dart` lebih konsisten dan tidak menambah ketergantungan baru.

**2. `class AppProvider extends ChangeNotifier`**

| Potongan | Arti |
| :--- | :--- |
| `class AppProvider` | Nama class. "Provider" di sini berarti *penyedia data* |
| `extends` | Mewarisi semua kemampuan class induk |
| `ChangeNotifier` | Class bawaan Flutter yang menyimpan daftar pendengar dan bisa memberi tahu mereka lewat `notifyListeners()` |

**Kenapa harus `ChangeNotifier`?** Karena `ChangeNotifierProvider` di `main.dart` membutuhkannya. Tanpa itu, kode tidak bisa dikompilasi.

**Catatan jujur**: saat ini aplikasi **tidak pernah** memanggil `notifyListeners()`, karena semua pembaruan dikirim lewat `Stream` dan `StreamBuilder`. Artinya `AppProvider` sebenarnya bisa dibuat sebagai class biasa. Pewarisan `ChangeNotifier` dipertahankan karena:

1. Struktur kode yang sudah ada tidak boleh diubah.
2. Kalau nanti butuh `context.watch<AppProvider>()` untuk data non-stream, sudah siap.

**3. `final _servoApi = ServoApiService();` dan `final _cardApi = CardApiService();`**

| Potongan | Arti |
| :--- | :--- |
| `final` | Tidak bisa diganti setelah dibuat |
| `_` di depan | **Privat**: hanya bisa diakses dari dalam file ini |
| `= ServoApiService()` | Membuat satu instance service saat `AppProvider` dibuat |

**Kenapa privat?** Supaya tidak ada kode lain yang memanggil `appProvider._servoApi.getServoStatus()` langsung, melewati provider. Semua akses harus lewat method publik, sehingga jeda polling dan pengelolaan state tetap terkendali di satu tempat.

**Kenapa dibuat sekali, bukan di setiap method?** Karena `AppProvider` sendiri dibuat sekali oleh `ChangeNotifierProvider`. Jadi `ServoApiService` dan `Dio` di dalamnya juga hanya satu selama aplikasi hidup. Ini menghemat alokasi objek dan membuat konfigurasi `Dio` bisa dipusatkan nanti.

**4. `ServoStatusModel? servoStatusModel;` dan `CardBridgeModel? cardBridgeModel;`**

- **`?`**: boleh `null`. Memang bernilai `null` sebelum polling pertama berhasil.
- Fungsinya sebagai **cache internal**: hasil polling terakhir selalu bisa dibaca tanpa menunggu stream.

**Kenapa UI tidak memakainya?** Karena `StreamBuilder` sudah membawa data terbaru di `snapshot`, dan membacanya dari provider berisiko menampilkan nilai yang tertinggal satu putaran. Kalau kamu ingin kode lebih ramping, dua field ini boleh dihapus tanpa memengaruhi tampilan sama sekali.

**5. Field tampilan tombol**

```dart
String textLeftButton = "Set Servo to 0";
String textRightButton = "Set Servo to 1";
Color colorLeftButton = const Color(0xffFF6500);
Color colorRightButton = const Color(0xff1E3E62);
```

| Field | Nilai | Keterangan |
| :--- | :--- | :--- |
| `textLeftButton` | `"Set Servo to 0"` | Label tombol kiri |
| `textRightButton` | `"Set Servo to 1"` | Label tombol kanan |
| `colorLeftButton` | `#FF6500` | Oranye |
| `colorRightButton` | `#1E3E62` | Biru tua |

**Kenapa data tampilan diletakkan di provider, bukan langsung di halaman?** Karena dengan begitu label dan warna bisa diubah dari satu tempat, dan nanti bisa dibuat dinamis. Contoh pengembangan: saat servo bernilai 1, label tombol kiri berubah menjadi "Kembalikan ke 0". Logikanya cukup ditulis di provider, halaman tidak perlu tahu.

**Format warna `0xffRRGGBB`:**

| Bagian | Arti | Contoh |
| :--- | :--- | :--- |
| `0x` | Penanda bilangan heksadesimal | - |
| `ff` | Alpha (transparansi), `ff` = penuh | - |
| `65` | Merah | `#FF6500` |
| `00` | Hijau | - |
| `FF` | Biru | - |

##### Bagian B: `getServoStatus()` - polling status servo

```dart
Stream<ServoStatusModel> getServoStatus() async* {
  while (true) {
    yield servoStatusModel = await _servoApi.getServoStatus();
    await Future.delayed(const Duration(seconds: 1));
  }
}
```

**1. `Stream<ServoStatusModel>` sebagai tipe kembalian**

| Tipe | Mengirim nilai | Contoh pemakaian |
| :--- | :--- | :--- |
| `Future<T>` | Sekali | Ambil satu data saat halaman dibuka |
| `Stream<T>` | Berkali-kali | Data yang berubah terus, seperti status servo |

Status servo berubah kapan saja (bisa diubah dari aplikasi ini, bisa juga dari perangkat lain). Karena itu `Stream` yang tepat: dia bisa mengirim nilai baru tanpa harus dipanggil ulang.

**2. `async*` (async generator)**

Tanda bintang penting. Perbandingannya:

| Penanda | Nama | Boleh `await` | Boleh `yield` | Menghasilkan |
| :--- | :--- | :--- | :--- | :--- |
| `async` | Fungsi asinkron | Ya | Tidak | `Future` |
| `async*` | Generator asinkron | Ya | Ya | `Stream` |

Kalau kamu menulis `async` tanpa bintang lalu memakai `yield`, compiler akan menolak dengan pesan `The 'yield' statement is only allowed in generator functions`.

**3. `while (true)`**

Loop tanpa henti. Stream ini memang dirancang berjalan terus selama aplikasi terbuka.

**Bahaya yang perlu dipahami**: karena tidak ada kondisi keluar, stream hanya berhenti kalau:

- Aplikasi ditutup.
- Terjadi error yang tidak tertangkap (lihat poin 7).
- Pendengar berhenti mendengarkan dan stream dibuang oleh garbage collector.

**4. `yield servoStatusModel = await _servoApi.getServoStatus();`**

Baris ini melakukan **tiga hal sekaligus**. Mari diurai dari dalam:

| Urutan | Operasi | Hasil |
| :--- | :--- | :--- |
| 1 | `_servoApi.getServoStatus()` | Memulai HTTP GET, mengembalikan `Future` |
| 2 | `await ...` | Menunggu sampai respons datang, hasilnya `ServoStatusModel` |
| 3 | `servoStatusModel = ...` | Menyimpan ke field (cache) |
| 4 | `yield ...` | Mengirim nilai ke pendengar |

**Kenapa `yield` itu wajib?** Tanpa `yield`, stream tetap berjalan tetapi **tidak pernah mengirim data**. Inilah bug pada versi lama:

```dart
// VERSI LAMA (salah)
Stream getServoStatus() async* {
  while (true) {
    servoStatusModel = await ServoApiService().getServoStatus();
    await Future.delayed(const Duration(seconds: 1));
    notifyListeners();
  }
}
```

Gejalanya: `StreamBuilder` selamanya di kondisi menunggu, dan teks status tidak pernah muncul. Tidak ada pesan error, karena secara sintaks kodenya sah. Bug semacam ini paling sulit dicari karena tidak ada yang "merah".

**5. `await Future.delayed(const Duration(seconds: 1));`**

Jeda 1 detik sebelum pengambilan berikutnya.

**Kenapa perlu jeda?** Tanpa jeda, loop akan menembak server secepat jaringan mengizinkan, bisa ratusan kali per detik. Akibatnya:

- Server kebanjiran request.
- Log Gin dipenuhi ribuan baris.
- Baterai perangkat terkuras.
- Aplikasi bisa dianggap melakukan *denial of service* terhadap backend sendiri.

**Kenapa 1 detik?** Kompromi antara responsif dan beban server. Untuk kontrol servo, 1 detik terasa cukup cepat. Kalau butuh lebih cepat, pertimbangkan WebSocket, bukan menurunkan interval menjadi 50 ms.

**6. Kapan stream benar-benar berhenti**

Ini perilaku yang sering mengejutkan: **error di dalam `async*` menghentikan stream secara permanen.**

Kalau server mati satu kali, `await _servoApi.getServoStatus()` melempar exception. Exception itu keluar dari generator, dan stream **selesai**. `while (true)` tidak melanjutkan putaran berikutnya. Akibatnya:

- `snapshot.hasError` bernilai `true`, pesan error tampil.
- Setelah server hidup lagi, data **tidak** kembali sendiri.
- Satu-satunya jalan keluar adalah restart aplikasi (atau keluar-masuk halaman).

**Kalau ingin polling tetap mencoba setelah gagal**, bungkus perulangannya:

```dart
Stream<ServoStatusModel> getServoStatus() async* {
  while (true) {
    try {
      yield servoStatusModel = await _servoApi.getServoStatus();
      await Future.delayed(const Duration(seconds: 1));
    } catch (e) {
      yield* Stream.error(e);
      await Future.delayed(const Duration(seconds: 2));
    }
  }
}
```

| Potongan baru | Arti |
| :--- | :--- |
| `try { ... }` | Menangkap error agar loop tidak ikut mati |
| `yield* Stream.error(e)` | Meneruskan error ke pendengar supaya `snapshot.hasError` tetap `true` |
| `await Future.delayed(2 detik)` | Jeda lebih panjang saat gagal, agar tidak membombardir server yang sedang mati |

Trade-off-nya: kode bertambah enam baris. Saya tidak menerapkannya di proyek ini supaya strukturnya tetap sama seperti aslinya, tetapi ini perbaikan yang layak dipertimbangkan untuk demo yang servernya sering dinyalakan-matikan.

##### Bagian C: `changeServoStatus()` - mengirim perintah

```dart
Future changeServoStatus({required String status}) =>
    _servoApi.writeServoStatus(status: status);
```

**1. `Future` tanpa parameter tipe**

Artinya hasilnya tidak dipakai. `AppProvider` hanya meneruskan, dan `onPressed` di halaman juga tidak menunggu hasilnya.

**2. `{required String status}`**

| Potongan | Arti |
| :--- | :--- |
| `{ ... }` | Named parameter, pemanggil menulis namanya |
| `required` | Wajib diisi, dicek saat kompilasi |
| `String status` | Tipe teks |

**Kenapa `String`, bukan `int`?** Karena nilainya ditempel ke URL (`/servo/update/0`). URL selalu teks. Kalau dikirim sebagai `int`, harus dikonversi dengan `.toString()` di suatu tempat, dan tempat terbaik untuk itu adalah di sini, bukan di halaman.

**Kenapa named parameter?** `changeServoStatus(status: "1")` jauh lebih jelas daripada `changeServoStatus("1")`. Kalau nanti ada parameter kedua (misalnya `servoId`), urutan tidak akan menjadi masalah.

**3. `=> _servoApi.writeServoStatus(status: status);`**

Bentuk singkat. Isi fungsi hanya meneruskan. Tidak perlu `async`/`await` di sini karena `writeServoStatus` sudah mengembalikan `Future`, dan `=>` meneruskannya apa adanya.

**4. Kenapa TIDAK ada `notifyListeners()`**

Versi lama memanggil `notifyListeners()` setelah mengirim perintah. Sekarang tidak, karena:

| Alasan | Penjelasan |
| :--- | :--- |
| Tidak ada pendengar | UI memakai `StreamBuilder`, bukan `context.watch<AppProvider>()` |
| Data belum berubah | `notifyListeners()` hanya memicu rebuild, tidak mengambil data baru |
| Risiko kebocoran stream | Rebuild bisa memicu pemanggilan `getServoStatus()` baru kalau diletakkan di `build()` |

Setelah perintah dikirim, polling berikutnya (maksimal 1 detik) akan mengirim nilai baru dan layar ikut berubah. Itu cara yang benar: tampilan mengikuti **kebenaran dari server**, bukan asumsi lokal.

**5. Apa yang terjadi kalau perintah gagal**

Kalau `PUT` gagal (server mati), exception naik ke pemanggil. Karena pemanggil (`onPressed`) tidak menangkapnya, kegagalan tidak terlihat. User mungkin menekan tombol berkali-kali tanpa tahu perintahnya tidak sampai.

Untuk demo, ini masih bisa diterima. Untuk pemakaian nyata, tangani di halaman dan tampilkan `SnackBar`.

##### Bagian D: `getUid()` - polling daftar kartu

```dart
Stream<CardBridgeModel> getUid() async* {
  while (true) {
    yield cardBridgeModel = await _cardApi.getUid();
    await Future.delayed(const Duration(seconds: 2));
  }
}
```

**1. Pola yang identik dengan `getServoStatus()`**

Perbedaannya hanya dua: tipe model (`CardBridgeModel`) dan jeda (**2 detik**).

**2. Kenapa 2 detik**

| Alasan | Penjelasan |
| :--- | :--- |
| Data tidak secepat servo | Kartu baru butuh waktu untuk ditempel, dibaca reader, lalu dikirim ke backend |
| Mengurangi beban | Daftar kartu biasanya jarang berubah |
| Log lebih bersih | Setengah jumlah request dibanding 1 detik |

**3. `yield cardBridgeModel = await _cardApi.getUid();`**

Sama seperti sebelumnya: ambil data, simpan ke cache, kirim ke pendengar. Tanpa `yield`, `ListView` tidak akan pernah terisi.

**4. Konsekuensi error yang sama**

Kalau `GET /cards` gagal sekali, stream daftar kartu juga berhenti permanen. Pesan `[ERROR]: Connection Error. Failed to get ID` akan bertahan sampai aplikasi di-restart.

##### Bagian E: `deleteUid()` - menghapus kartu

```dart
Future deleteUid({required String uid}) => _cardApi.deleteCard(idCard: uid);
```

**1. Penerjemahan nama parameter**

| Di provider | Di service | Di backend Go |
| :--- | :--- | :--- |
| `uid` | `idCard` | `id` |

Ketiganya menunjuk hal yang sama. Nama berbeda karena setiap lapisan mengikuti konvensi asalnya: `uid` lebih akurat secara domain (UID kartu), `idCard` mengikuti nama di repository Go.

**2. Kenapa tidak ada `notifyListeners()`**

Sama seperti `changeServoStatus`: setelah `DELETE` berhasil, daftar di layar masih menampilkan kartu tersebut sampai polling 2 detik berikutnya menarik data baru.

**Kalau ingin kartu langsung hilang**, ada dua cara:

```dart
// Cara 1: hapus dari list lokal, lalu beri tahu UI
Future deleteUid({required String uid}) async {
  await _cardApi.deleteCard(idCard: uid);
  cardBridgeModel?.result.removeWhere((e) => e.id == uid);
  notifyListeners();
}

// Cara 2: paksa tarik ulang data segera
Future deleteUid({required String uid}) async {
  await _cardApi.deleteCard(idCard: uid);
  cardBridgeModel = await _cardApi.getUid();
  notifyListeners();
}
```

Cara 1 lebih cepat tetapi membuat UI dan server bisa berbeda sementara. Cara 2 lebih jujur karena menampilkan hasil dari server. Untuk aplikasi ini, menunggu polling sudah cukup.

##### Bagian F: Ringkasan API internal `AppProvider`

| Anggota | Jenis | Kembalian | Dipakai oleh |
| :--- | :--- | :--- | :--- |
| `getServoStatus()` | method | `Stream<ServoStatusModel>` | `servoStream` di `HomePage` |
| `changeServoStatus(status:)` | method | `Future` | Tombol kiri dan kanan |
| `getUid()` | method | `Stream<CardBridgeModel>` | `uidStream` di `HomePage` |
| `deleteUid(uid:)` | method | `Future` | Ikon sampah |
| `textLeftButton` | field | `String` | Label tombol kiri |
| `textRightButton` | field | `String` | Label tombol kanan |
| `colorLeftButton` | field | `Color` | Warna tombol kiri |
| `colorRightButton` | field | `Color` | Warna tombol kanan |
| `servoStatusModel` | field | `ServoStatusModel?` | Cache internal |
| `cardBridgeModel` | field | `CardBridgeModel?` | Cache internal |

##### Bagian G: Kesalahan yang pernah ada di file ini

| Kesalahan | Gejala | Perbaikan |
| :--- | :--- | :--- |
| `getServoStatus()` tanpa `yield` | Status servo tidak pernah muncul, tanpa error | Tambahkan `yield` |
| `ServoApiService()` dipanggil di setiap method | Objek dan koneksi baru dibuat terus | Simpan sebagai field `final` |
| `notifyListeners()` di dalam loop polling | Request menumpuk karena setiap notifikasi memicu rebuild | Hapus, karena UI memakai stream |
| Tipe `Stream` tanpa parameter | Kehilangan pengecekan tipe | `Stream<ServoStatusModel>` |
| Field `servoStatus` (`String`) terpisah | Duplikasi data dengan `servoStatusModel` | Hapus, cukup satu sumber |

---

### 6.6. `widget/custom_servo_button.dart` (Tombol yang Bisa Dipakai Ulang)

**Tugas**: menampilkan dua tombol berdampingan, dengan label, warna, dan aksi yang ditentukan dari luar. Dibuat terpisah supaya `home_page.dart` tidak penuh dengan pengaturan `ElevatedButton`.

#### KODE:
```dart
import 'package:flutter/material.dart';

class CustomServoButton extends StatelessWidget {
  final String textLeftButton;
  final String textRightButton;
  final Color colorLeftButton;
  final Color colorRightButton;
  final VoidCallback onTapLeftButton;
  final VoidCallback onTapRightButton;

  const CustomServoButton({
    super.key,
    required this.textLeftButton,
    required this.textRightButton,
    required this.colorLeftButton,
    required this.colorRightButton,
    required this.onTapLeftButton,
    required this.onTapRightButton,
  });

  Widget _button(String text, Color color, VoidCallback onTap) {
    return ElevatedButton(
      style: ElevatedButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 40, vertical: 20),
        backgroundColor: color,
      ),
      onPressed: onTap,
      child: Text(text, style: const TextStyle(color: Colors.white)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        _button(textLeftButton, colorLeftButton, onTapLeftButton),
        const SizedBox(width: 20),
        _button(textRightButton, colorRightButton, onTapRightButton),
      ],
    );
  }
}
```

#### PENJELASAN MENDETAIL:

**1. Kenapa widget ini dipisah dari halaman**

Kalau tombol ditulis langsung di `home_page.dart`, file itu akan berisi dua blok `ElevatedButton` yang panjang dan berulang. Dengan dipisah:

- `home_page.dart` cukup menulis satu widget dengan enam parameter.
- Gaya tombol (padding, warna teks) cukup diubah di satu tempat.
- Widget bisa dipakai di halaman lain tanpa menyalin kode.

**2. `extends StatelessWidget`**

Widget ini tidak menyimpan state. Semua yang ditampilkan berasal dari constructor. Kalau nanti tombol perlu menampilkan status "sedang mengirim", barulah berubah menjadi `StatefulWidget`.

**3. Semua field `final`**

```dart
final String textLeftButton;
final String textRightButton;
final Color colorLeftButton;
final Color colorRightButton;
final VoidCallback onTapLeftButton;
final VoidCallback onTapRightButton;
```

| Alasan | Penjelasan |
| :--- | :--- |
| Aturan Flutter | Widget bersifat *immutable* (tidak berubah). Field non-final akan ditolak analyzer |
| Keamanan | Nilai tidak bisa berubah di tengah jalan tanpa membuat widget baru |
| `const` | Hanya widget dengan semua field `final` yang bisa dibuat `const` |

**Versi lama** memakai `String textLeftButton;` tanpa `final`. Kode itu masih bisa jalan, tetapi analyzer memberi peringatan `This class (or a class that this class inherits from) is marked as '@immutable', but one or more of its instance fields aren't final`. Selain itu, widget tidak bisa dibuat `const`, sehingga Flutter harus membangun ulang setiap kali parent rebuild.

**4. `VoidCallback`**

```dart
final VoidCallback onTapLeftButton;
```

| Tipe | Arti | Cocok untuk |
| :--- | :--- | :--- |
| `VoidCallback` | `void Function()`, tanpa parameter, tanpa nilai balik | Callback tombol |
| `Function()` | Fungsi apa pun tanpa parameter | Terlalu longgar |
| `void Function()` | Sama dengan `VoidCallback` | Boleh, tetapi lebih panjang |

**Kenapa bukan `Function()`?** Versi lama memakai `Function()`. Masalahnya, `Function` menerima argumen apa pun, sehingga kesalahan seperti mengirim callback yang butuh parameter tidak terdeteksi saat kompilasi. `VoidCallback` lebih ketat dan lebih tepat maksudnya.

**5. `const CustomServoButton({...})`**

| Potongan | Arti |
| :--- | :--- |
| `const` | Objek bisa dibuat saat kompilasi |
| `super.key` | Meneruskan `key` ke `StatelessWidget`. Dipakai Flutter untuk mengenali widget antar rebuild |
| `required this.textLeftButton` | Parameter wajib, langsung mengisi field |

**Kenapa `super.key` dan bukan `Key? key` lalu `: super(key: key)`?** Fitur *super parameters* (Dart 2.17+) membuat penulisan lebih singkat. Keduanya identik hasilnya.

**6. Helper `_button(...)`**

```dart
Widget _button(String text, Color color, VoidCallback onTap) { ... }
```

**Kenapa dibuat?** Dua tombol punya gaya yang persis sama. Tanpa helper, kode `ElevatedButton` ditulis dua kali, dan setiap perubahan padding harus dilakukan dua kali. Dengan helper, cukup satu.

**Kenapa namanya diawali `_`?** Privat, hanya untuk dipakai di dalam file ini. Ini bukan method yang perlu diketahui pemakai widget.

**Kenapa mengembalikan `Widget`, bukan `ElevatedButton`?** Lebih fleksibel: kalau nanti tombolnya diganti `FilledButton` atau `OutlinedButton`, tanda tangan method tidak berubah.

**7. `ElevatedButton.styleFrom(...)`**

```dart
style: ElevatedButton.styleFrom(
  padding: const EdgeInsets.symmetric(horizontal: 40, vertical: 20),
  backgroundColor: color,
),
```

| Potongan | Arti |
| :--- | :--- |
| `styleFrom` | Membuat `ButtonStyle` langsung dari nilai, tanpa menulis objek panjang |
| `EdgeInsets.symmetric(horizontal: 40, vertical: 20)` | Jarak dalam: 40 px kiri-kanan, 20 px atas-bawah |
| `backgroundColor` | Warna latar tombol |

**Kenapa padding besar?** Untuk demo di layar sentuh, tombol besar lebih mudah ditekan dan terlihat jelas dari jauh. Ukuran hasilnya sekitar 160x60 px, jauh di atas standar minimal area sentuh 44x44 px.

**8. `onPressed: onTap`**

Boleh dioper langsung karena tipenya sudah sama (`VoidCallback`). Versi lama menulis:

```dart
onPressed: () {
  onTapLeftButton();
},
```

Itu membuat fungsi baru yang hanya memanggil fungsi lain. Hasilnya sama, tetapi menambah satu lapisan yang tidak perlu. Bedanya baru terasa kalau kamu ingin melakukan sesuatu **sebelum atau sesudah** memanggil callback:

```dart
onPressed: () {
  print("tombol ditekan");
  onTap();
},
```

**9. `Text(text, style: const TextStyle(color: Colors.white))`**

- Teks putih di atas oranye dan biru tua.
- **`const`** pada `TextStyle` supaya tidak dibuat ulang setiap rebuild.

**Catatan kontras aksesibilitas:**

| Kombinasi | Rasio kontras | Standar WCAG AA (teks normal) | Status |
| :--- | :--- | :--- | :--- |
| Putih di `#FF6500` | sekitar 2.9:1 | 4.5:1 | Belum lolos |
| Putih di `#1E3E62` | sekitar 11:1 | 4.5:1 | Lolos |

Untuk demo, teks tombol oranye masih terbaca. Kalau aplikasi ini dipakai lebih luas, ganti warnanya menjadi `Colors.black87` agar kontrasnya naik menjadi sekitar 8:1. Saya tidak mengubahnya karena warna itu bagian dari desain yang sudah ada.

**10. `build()` dan tata letak**

```dart
return Row(
  mainAxisAlignment: MainAxisAlignment.center,
  children: [
    _button(textLeftButton, colorLeftButton, onTapLeftButton),
    const SizedBox(width: 20),
    _button(textRightButton, colorRightButton, onTapRightButton),
  ],
);
```

| Potongan | Arti |
| :--- | :--- |
| `Row` | Menyusun anak secara horizontal |
| `mainAxisAlignment: center` | Grup tombol berada di tengah layar |
| `SizedBox(width: 20)` | Jarak 20 px antar tombol |

**11. Cara memakai ulang widget ini**

```dart
CustomServoButton(
  textLeftButton: "Tutup",
  textRightButton: "Buka",
  colorLeftButton: Colors.red,
  colorRightButton: Colors.green,
  onTapLeftButton: () => print("tutup"),
  onTapRightButton: () => print("buka"),
)
```

Tidak ada ketergantungan pada `AppProvider` atau `Dio`, jadi widget ini bisa dipakai di halaman mana pun, bahkan di proyek lain.

**12. Kesalahan yang pernah ada**

| Kesalahan | Akibat | Perbaikan |
| :--- | :--- | :--- |
| Field tanpa `final` | Peringatan `@immutable`, tidak bisa `const` | Tambahkan `final` |
| `Function()` | Tipe terlalu longgar | `VoidCallback` |
| Dua blok `ElevatedButton` identik | Perubahan harus dilakukan dua kali | Helper `_button` |
| `onPressed: () { onTap(); }` | Lapisan tidak perlu | `onPressed: onTap` |

---
### 6.7. `screens/home_page.dart` (Halaman Utama)

**Tugas**: satu-satunya halaman aplikasi. Menampilkan AppBar, dua tombol servo, teks status servo, judul daftar kartu, dan daftar UID kartu yang bisa dihapus.

#### KODE:
```dart
import 'package:bab8/provider/app_provider.dart';
import 'package:bab8/widget/custom_servo_button.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  // Stream dibuat sekali saja, bukan di setiap build.
  late final appProvider = context.read<AppProvider>();
  late final servoStream = appProvider.getServoStatus();
  late final uidStream = appProvider.getUid();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Flutter Servo & Cards Control',
          style: TextStyle(color: Colors.white),
        ),
        backgroundColor: const Color(0xff0B192C),
        centerTitle: true,
      ),
      body: Column(
        children: [
          const SizedBox(height: 50),
          CustomServoButton(
            textLeftButton: appProvider.textLeftButton,
            textRightButton: appProvider.textRightButton,
            colorLeftButton: appProvider.colorLeftButton,
            colorRightButton: appProvider.colorRightButton,
            onTapLeftButton: () => appProvider.changeServoStatus(status: "0"),
            onTapRightButton: () => appProvider.changeServoStatus(status: "1"),
          ),
          const SizedBox(height: 30),
          StreamBuilder(
            stream: servoStream,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return Text(
                  "[ERROR]: Failed to get servo status: ${snapshot.error}",
                );
              }
              if (!snapshot.hasData) return const CircularProgressIndicator();
              final servo = snapshot.data!.result;
              if (servo.isEmpty) return const Text("Servo status: no data");
              return Text(
                "Servo Status: ${servo.first.srvStatus}",
                style: const TextStyle(fontSize: 20),
              );
            },
          ),
          const SizedBox(height: 40),
          Container(
            width: double.infinity,
            decoration: const BoxDecoration(
              border: Border(top: BorderSide(width: 3, color: Colors.black)),
              borderRadius: BorderRadius.vertical(top: Radius.circular(40)),
            ),
            child: const Column(
              children: [SizedBox(height: 30), Text("Card ID Register:")],
            ),
          ),
          Expanded(
            child: StreamBuilder(
              stream: uidStream,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return const Center(
                    child: Text("[ERROR]: Connection Error. Failed to get ID"),
                  );
                }
                if (!snapshot.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                final cards = snapshot.data!.result;
                if (cards.isEmpty) {
                  return const Center(child: Text("Belum ada kartu terdaftar"));
                }
                return ListView.builder(
                  itemCount: cards.length,
                  itemBuilder: (context, index) => Padding(
                    padding: const EdgeInsets.symmetric(
                      vertical: 10,
                      horizontal: 40,
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(cards[index].id),
                        IconButton(
                          icon: const Icon(Icons.delete),
                          tooltip: "Hapus kartu",
                          onPressed: () =>
                              appProvider.deleteUid(uid: cards[index].id),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
```

#### PENJELASAN MENDETAIL:

##### Bagian A: Kenapa `StatefulWidget`, bukan `StatelessWidget`

**1. Alasan teknisnya sederhana**

`StreamBuilder` butuh objek `Stream`. Kalau stream dibuat di dalam `build()`, setiap kali halaman dibangun ulang, stream baru ikut dibuat. Setiap stream baru memulai polling dari nol, dan stream lama tidak otomatis berhenti.

Akibat yang terlihat di versi lama:

- Server menerima request berlipat setiap kali layar di-rebuild (misalnya saat jendela di-resize).
- Dua `StreamBuilder` bisa menampilkan data dari dua polling berbeda pada saat yang sama.
- Log backend dipenuhi request yang tidak perlu.

Dengan `StatefulWidget`, ada tempat penyimpanan yang **hidup selama halaman ada**, yaitu objek `State`. Di situlah stream disimpan sekali.

**2. Perbandingan konkret**

```dart
// SALAH: stream baru setiap build
Widget build(BuildContext context) {
  final stream = appProvider.getServoStatus();
  return StreamBuilder(stream: stream, ...);
}
```

```dart
// BENAR: stream dibuat sekali, dipakai terus
late final servoStream = appProvider.getServoStatus();
```

| Aspek | Dibuat di `build()` | Dibuat di field `State` |
| :--- | :--- | :--- |
| Jumlah stream | Satu per rebuild | Satu selama halaman hidup |
| Request ke server | Menumpuk | Stabil, satu per interval |
| Data yang tampil | Bisa campur dari dua polling | Selalu dari polling yang sama |
| Beban memori | Naik terus | Tetap |

##### Bagian B: Tiga baris `late final`

```dart
late final appProvider = context.read<AppProvider>();
late final servoStream = appProvider.getServoStatus();
late final uidStream = appProvider.getUid();
```

**1. `late`**

Menunda inisialisasi sampai field pertama kali dibaca. Ini **wajib** di sini karena `context.read<AppProvider>()` tidak boleh dipanggil saat objek `State` dibuat. Pada saat `initState()` berjalan, widget belum terpasang penuh di pohon widget, sehingga mencari Provider lewat `context` akan gagal dengan pesan:

```text
dependOnInheritedWidgetOfExactType<_InheritedProviderScope<AppProvider?>>() or dependOnInheritedElement() was called before _HomePageState.initState() completed.
```

Dengan `late`, pembacaan `context` baru terjadi saat `build()` pertama, ketika posisi widget sudah sah.

**2. `final`**

Setelah diisi, nilainya tidak boleh diganti. Ini penting: kalau `servoStream` bisa diganti di tengah jalan, stream lama akan terus berjalan tanpa ada yang mendengarkan, dan itu kebocoran.

**3. `context.read<AppProvider>()`**

| Potongan | Arti |
| :--- | :--- |
| `context` | Posisi widget di pohon widget |
| `.read<T>()` | Ambil objek `T` dari Provider terdekat di atas, **tanpa** ikut memantau perubahannya |
| `<AppProvider>` | Tipe yang dicari |

**Kenapa `read` dan bukan `watch`?** `watch` membuat widget ikut dibangun ulang setiap kali provider memanggil `notifyListeners()`. Di file ini tidak ada `notifyListeners()` sama sekali, jadi `watch` hanya menambah ketergantungan tanpa manfaat. `read` cukup: ambil sekali, pakai terus.

**4. Urutan ketiga baris itu penting**

`servoStream` bergantung pada `appProvider`, jadi `appProvider` harus ada lebih dulu. Kalau dibalik, Dart akan error karena `appProvider` belum diinisialisasi. Dengan `late`, urutannya tetap aman karena setiap baris baru dihitung saat dipakai.

##### Bagian C: `Scaffold` dan `AppBar`

```dart
return Scaffold(
  appBar: AppBar(
    title: const Text(
      'Flutter Servo & Cards Control',
      style: TextStyle(color: Colors.white),
    ),
    backgroundColor: const Color(0xff0B192C),
    centerTitle: true,
  ),
  body: Column(...),
);
```

| Potongan | Arti |
| :--- | :--- |
| `Scaffold` | Kerangka halaman Material: menyediakan slot `appBar`, `body`, `floatingActionButton`, `bottomNavigationBar` |
| `appBar` | Batang judul di atas layar |
| `title` | Isi judul, di sini sebuah `Text` |
| `backgroundColor` | Warna latar AppBar, `#0B192C` (biru sangat tua) |
| `centerTitle: true` | Judul di tengah, bukan di kiri |

**Kontras teks judul:** putih di `#0B192C` menghasilkan rasio sekitar 17:1, jauh di atas ambang WCAG AA 4.5:1. Aman dibaca.

**Kenapa `const` pada `Text` dan `TextStyle`?** Supaya Flutter tidak membuat ulang objek yang sama setiap rebuild. Efeknya kecil di halaman ini, tetapi ini kebiasaan yang benar dan analyzer memang menyarankannya.

##### Bagian D: Susunan `Column`

```dart
body: Column(
  children: [
    const SizedBox(height: 50),
    CustomServoButton(...),
    const SizedBox(height: 30),
    StreamBuilder(...),   // status servo
    const SizedBox(height: 40),
    Container(...),       // judul "Card ID Register:"
    Expanded(
      child: StreamBuilder(...),  // daftar kartu
    ),
  ],
);
```

Susunan dari atas ke bawah:

| Urutan | Widget | Tinggi | Fungsi |
| :--- | :--- | :--- | :--- |
| 1 | `SizedBox(height: 50)` | 50 px | Jarak dari AppBar |
| 2 | `CustomServoButton` | mengikuti isi | Dua tombol servo |
| 3 | `SizedBox(height: 30)` | 30 px | Jarak ke teks status |
| 4 | `StreamBuilder` servo | mengikuti isi | Teks "Servo Status: n" |
| 5 | `SizedBox(height: 40)` | 40 px | Jarak ke bagian kartu |
| 6 | `Container` | mengikuti isi | Garis pemisah + judul daftar |
| 7 | `Expanded` | **sisa layar** | Daftar kartu yang bisa digulir |

**Kenapa `Expanded` wajib di anak terakhir?**

`Column` menyusun anak dari atas ke bawah dengan tinggi sesuai isinya. `ListView` di dalamnya ingin setinggi mungkin, dan itu tidak terbatas. Tanpa `Expanded`, Flutter akan melempar:

```text
RenderFlex children have non-zero flex but incoming height constraints are unbounded.
```

`Expanded` memberi tahu `Column`: "beri anak ini sisa ruang yang ada". Dengan begitu `ListView` tahu batas tingginya dan bisa menggulir.

**Kenapa `SizedBox` dan bukan `Padding`?** `SizedBox` hanya menambah ruang kosong, tanpa membungkus anak. `Padding` membungkus anak dan menambah jarak di dalamnya. Untuk jarak antar elemen, `SizedBox` lebih tepat dan lebih murah.

##### Bagian E: Tombol servo

```dart
CustomServoButton(
  textLeftButton: appProvider.textLeftButton,
  textRightButton: appProvider.textRightButton,
  colorLeftButton: appProvider.colorLeftButton,
  colorRightButton: appProvider.colorRightButton,
  onTapLeftButton: () => appProvider.changeServoStatus(status: "0"),
  onTapRightButton: () => appProvider.changeServoStatus(status: "1"),
),
```

**1. Halaman tidak tahu warna dan label**

Semua nilai tampilan diambil dari `AppProvider`. Halaman hanya menyalurkan. Kalau nanti label berubah menjadi "Buka" dan "Tutup", cukup ubah di provider.

**2. `() => appProvider.changeServoStatus(status: "0")`**

| Potongan | Arti |
| :--- | :--- |
| `()` | Fungsi tanpa parameter, sesuai tipe `VoidCallback` |
| `=>` | Isi fungsi satu ekspresi |
| `changeServoStatus(status: "0")` | Panggil method provider, kirim teks `"0"` |

**Kenapa `"0"` sebagai teks, bukan angka `0`?** Karena nilainya akan ditempel ke URL `/servo/update/0`. Di sisi backend, route-nya `:srv_status` dan nilainya dibaca sebagai teks lalu dikonversi ke angka oleh controller. Mengirim teks dari sini menghindari konversi ganda.

**3. Fungsi ini tidak di-`await`**

`changeServoStatus` mengembalikan `Future`, tetapi di sini hasilnya diabaikan. Konsekuensinya:

- Tombol langsung kembali ke posisi normal, tanpa indikator "sedang mengirim".
- Kalau `PUT` gagal, tidak ada pemberitahuan apa pun.
- Layar baru berubah setelah polling berikutnya menemukan nilai baru.

Untuk demo ini masih wajar. Kalau ingin umpan balik, ubah menjadi:

```dart
onTapLeftButton: () async {
  try {
    await appProvider.changeServoStatus(status: "0");
  } catch (e) {
    // tampilkan SnackBar
  }
},
```

**Kenapa tidak ada pengecekan `context.mounted` di sini?** Karena setelah `await`, kode tidak memakai `context` sama sekali. Pengecekan itu hanya wajib kalau kamu memakai `context` setelah operasi asinkron.

##### Bagian F: `StreamBuilder` status servo

```dart
StreamBuilder(
  stream: servoStream,
  builder: (context, snapshot) {
    if (snapshot.hasError) {
      return Text(
        "[ERROR]: Failed to get servo status: ${snapshot.error}",
      );
    }
    if (!snapshot.hasData) return const CircularProgressIndicator();
    final servo = snapshot.data!.result;
    if (servo.isEmpty) return const Text("Servo status: no data");
    return Text(
      "Servo Status: ${servo.first.srvStatus}",
      style: const TextStyle(fontSize: 20),
    );
  },
),
```

**1. Apa itu `StreamBuilder`**

Widget yang mendengarkan sebuah `Stream`, lalu memanggil `builder` setiap kali ada data baru, error, atau saat stream selesai. Kamu tidak perlu `setState` sendiri; `StreamBuilder` yang mengurusnya.

**2. Empat kondisi yang ditangani**

| Kondisi | Cek | Yang ditampilkan |
| :--- | :--- | :--- |
| Error | `snapshot.hasError` | Teks error, ditambah isi `snapshot.error` |
| Belum ada data | `!snapshot.hasData` | `CircularProgressIndicator` (spinner) |
| Data ada, list kosong | `servo.isEmpty` | `Servo status: no data` |
| Data ada, list berisi | sisanya | Teks status servo |

**3. `snapshot.data!.result` dan `servo.first.srvStatus`**

Diurai dari kiri ke kanan:

| Potongan | Arti |
| :--- | :--- |
| `snapshot.data` | Objek `ServoStatusModel?`, boleh `null` |
| `!` | "Saya yakin ini bukan null." Kalau salah, crash |
| `.result` | `List<Result>` |
| `final servo` | Variabel lokal, hanya untuk mempersingkat |
| `servo.isEmpty` | Cek apakah daftar kosong sebelum mengambil elemen |
| `.first` | Ambil elemen pertama |

**Kenapa `!` aman di sini?** Karena baris sebelumnya sudah memastikan `snapshot.hasData` bernilai `true`. Kalau `hasData` benar, `data` pasti bukan `null`. `first` juga aman karena `servo.isEmpty` sudah dicek tepat sebelumnya.

**4. Daftar kosong sudah ditangani**

Backend `testbab7` bisa mengembalikan `{"result": []}` kalau tabel `servo` kosong. Kode sekarang tidak mengakses `result[0]` langsung. Dia memeriksa `servo.isEmpty` lebih dulu, lalu menampilkan `Servo status: no data`. Tidak ada `RangeError`, dan layar tetap memberi tahu user bahwa data servo belum ada.

Kalau kamu ingin pesan yang lebih jelas, ganti teks itu menjadi `"Servo belum terdaftar"`. Perubahannya hanya satu string, bukan logika.

**5. Kenapa spinner, bukan teks kosong**

Menampilkan `CircularProgressIndicator` memberi tahu user bahwa aplikasi sedang bekerja. Kalau layar dibiarkan kosong, user tidak bisa membedakan "sedang memuat" dari "rusak".

##### Bagian G: `Container` judul daftar kartu

```dart
Container(
  width: double.infinity,
  decoration: const BoxDecoration(
    border: Border(top: BorderSide(width: 3, color: Colors.black)),
    borderRadius: BorderRadius.vertical(top: Radius.circular(40)),
  ),
  child: const Column(
    children: [SizedBox(height: 30), Text("Card ID Register:")],
  ),
),
```

| Potongan | Arti |
| :--- | :--- |
| `width: double.infinity` | Lebar mengikuti induk, bukan mengikuti isi |
| `Border(top: BorderSide(width: 3, ...))` | Garis hitam tebal 3 px di sisi atas |
| `BorderRadius.vertical(top: Radius.circular(40))` | Sudut atas membulat 40 px |
| `Column` dengan `SizedBox` lalu `Text` | Jarak 30 px, lalu judul |

**Catatan desain:** `borderRadius` pada `Container` **tidak memotong** garis `border` di sudut. Garis atas tetap lurus sampai ujung, sementara sudutnya membulat. Kalau maksudnya garis ikut melengkung, `border` harus dipindah ke `BoxDecoration` dengan `borderRadius` yang sama dan `border` yang menutupi semua sisi, atau dibungkus `ClipRRect`.

**Kenapa `Column`-nya `const`?** Seluruh isinya statis. Dengan `const`, Flutter tidak membangun ulang bagian ini sama sekali saat data berubah.

##### Bagian H: `StreamBuilder` daftar kartu

```dart
Expanded(
  child: StreamBuilder(
    stream: uidStream,
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return const Center(
          child: Text("[ERROR]: Connection Error. Failed to get ID"),
        );
      }
      if (!snapshot.hasData) {
        return const Center(child: CircularProgressIndicator());
      }
      final cards = snapshot.data!.result;
      if (cards.isEmpty) {
        return const Center(child: Text("Belum ada kartu terdaftar"));
      }
      return ListView.builder(...);
    },
  ),
),
```

**1. Empat kondisi yang ditangani**

Sama seperti `StreamBuilder` servo, yang ini juga menangani daftar kosong. Bedanya, pesan untuk daftar kartu kosong adalah "Belum ada kartu terdaftar", sedangkan untuk servo "Servo status: no data". Ini penting karena `ListView` dengan nol item akan tampil sebagai area kosong tanpa penjelasan.

| Kondisi | Yang tampil |
| :--- | :--- |
| Error | Teks error di tengah |
| Belum ada data | Spinner di tengah |
| Data ada, list kosong | "Belum ada kartu terdaftar" |
| Data ada, list berisi | `ListView` |

**2. `final cards = snapshot.data!.result;`**

Variabel lokal untuk mempersingkat. Tanpa ini, setiap akses harus menulis `snapshot.data!.result` lengkap. Selain itu, `final` mencegah perubahan tak sengaja.

**3. `ListView.builder`**

| Potongan | Arti |
| :--- | :--- |
| `ListView.builder` | Daftar yang membangun item **hanya saat terlihat** |
| `itemCount: cards.length` | Jumlah item |
| `itemBuilder: (context, index) => ...` | Fungsi yang mengembalikan widget untuk indeks tertentu |

**Kenapa `builder`, bukan `ListView(children: [...])`?** Versi `children` membangun **semua** item sekaligus, bahkan yang tidak terlihat. Kalau daftar kartu berisi ratusan UID, itu boros. `builder` hanya membangun yang tampil di layar, jadi biayanya tetap walau data bertambah.

**4. `Padding` per baris**

```dart
padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 40),
```

| Nilai | Arti |
| :--- | :--- |
| `vertical: 10` | 10 px atas dan bawah per baris |
| `horizontal: 40` | 40 px kiri dan kanan, menyamakan margin dengan konten lain |

**5. `Row` dengan `spaceBetween`**

```dart
Row(
  mainAxisAlignment: MainAxisAlignment.spaceBetween,
  children: [
    Text(cards[index].id),
    IconButton(...),
  ],
),
```

`spaceBetween` menaruh anak pertama di kiri dan anak terakhir di kanan, dengan sisa ruang di tengah. Hasilnya: UID di kiri, tombol hapus di kanan. Ini lebih rapi daripada menulis `Spacer()` manual.

**6. `IconButton` hapus**

```dart
IconButton(
  icon: const Icon(Icons.delete),
  tooltip: "Hapus kartu",
  onPressed: () => appProvider.deleteUid(uid: cards[index].id),
),
```

| Potongan | Arti |
| :--- | :--- |
| `Icons.delete` | Ikon tempat sampah bawaan Material |
| `tooltip` | Teks yang muncul saat ikon ditekan lama, dan dibacakan pembaca layar |
| `onPressed` | Aksi saat ditekan |

**Kenapa `tooltip` penting?** Ikon saja tidak bisa dibaca pembaca layar. Dengan `tooltip`, pengguna VoiceOver atau TalkBack mendengar "Hapus kartu". Ini salah satu syarat aksesibilitas yang murah dan wajib.

**7. Tidak ada konfirmasi sebelum menghapus**

Saat ikon ditekan, `DELETE` langsung dikirim. Tidak ada dialog "Yakin?". Untuk aplikasi demo ini wajar, tetapi untuk data nyata, penghapusan tanpa konfirmasi adalah masalah: salah tekan berarti data hilang, dan tidak ada tombol undo.

Kalau ingin menambahkan konfirmasi, bentuknya seperti ini:

```dart
onPressed: () async {
  final yakin = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text("Hapus kartu?"),
      content: Text("UID ${cards[index].id} akan dihapus permanen."),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text("Batal")),
        TextButton(onPressed: () => Navigator.pop(context, true), child: const Text("Hapus")),
      ],
    ),
  );
  if (yakin == true) {
    await appProvider.deleteUid(uid: cards[index].id);
  }
},
```

**8. Kesalahan yang pernah ada di file ini**

| Kesalahan | Gejala | Perbaikan |
| :--- | :--- | :--- |
| Stream dibuat di dalam `build()` | Request menumpuk, data campur | Pindah ke field `late final` |
| `context.read` dipanggil di `initState()` | Error "called before initState completed" | Pakai `late final` yang dihitung saat `build` |
| Tanpa `Expanded` pada `ListView` | Error "unbounded height" | Bungkus dengan `Expanded` |
| Tanpa cek `cards.isEmpty` | Area kosong tanpa penjelasan | Tambah teks "Belum ada kartu terdaftar" |
| Tanpa `tooltip` pada `IconButton` | Tidak terbaca pembaca layar | Tambah `tooltip` |

---
### 6.8. `main.dart` (Titik Masuk Aplikasi)

**Tugas**: menjalankan aplikasi, menyiapkan `AppProvider` agar bisa diakses semua widget di bawahnya, dan menentukan halaman pertama yang dibuka.

#### KODE:
```dart
import 'package:bab8/provider/app_provider.dart';
import 'package:bab8/screens/home_page.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

void main() => runApp(const MyApp());

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (_) => AppProvider(),
      child: MaterialApp(
        title: "MCS BAB 8",
        theme: ThemeData(primarySwatch: Colors.blue, useMaterial3: true),
        debugShowCheckedModeBanner: false,
        home: const HomePage(),
      ),
    );
  }
}
```

#### PENJELASAN MENDETAIL:

**1. `void main() => runApp(const MyApp());`**

| Potongan | Arti |
| :--- | :--- |
| `void` | Fungsi tidak mengembalikan nilai |
| `main()` | Nama fungsi yang dicari Dart saat aplikasi dimulai. Wajib ada, hanya satu per aplikasi |
| `=>` | Bentuk singkat, isi fungsi di kanan |
| `runApp(...)` | Menyerahkan widget teratas ke Flutter, lalu Flutter mulai menggambar |
| `const MyApp()` | Widget dibuat saat kompilasi, bukan saat runtime |

Bentuk panjangnya:

```dart
void main() {
  runApp(const MyApp());
}
```

Keduanya identik. Versi panah dipakai karena lebih pendek dan tidak ada logika lain di dalam `main`.

**2. Kenapa `main` tidak memakai `async` dan `WidgetsFlutterBinding.ensureInitialized()`**

Banyak contoh Flutter memakai keduanya. Itu hanya diperlukan kalau sebelum `runApp` kamu melakukan hal yang butuh binding, misalnya:

- Membaca `SharedPreferences`.
- Menginisialisasi Firebase.
- Mengatur orientasi layar.

Aplikasi ini tidak melakukan apa pun sebelum `runApp`, jadi keduanya tidak perlu. Menambahkannya hanya menambah baris tanpa efek.

**3. `class MyApp extends StatelessWidget`**

`MyApp` tidak menyimpan state. Isinya hanya menyusun konfigurasi aplikasi. Kalau nanti perlu tema dinamis (mode gelap, ganti warna), barulah berubah menjadi `StatefulWidget`.

**4. `ChangeNotifierProvider`**

```dart
ChangeNotifierProvider(
  create: (_) => AppProvider(),
  child: MaterialApp(...),
),
```

| Potongan | Arti |
| :--- | :--- |
| `ChangeNotifierProvider` | Widget dari package `provider` yang menaruh satu objek `ChangeNotifier` di pohon widget |
| `create: (_) => AppProvider()` | Fungsi yang dipanggil **sekali** untuk membuat objek |
| `_` | Parameter `BuildContext` yang tidak dipakai, jadi diberi nama `_` |
| `child` | Seluruh aplikasi di bawahnya bisa mengakses provider ini |

**Kenapa `create` dan bukan `value`?**

| Cara | Kapan dipakai |
| :--- | :--- |
| `create: (_) => AppProvider()` | Objek dimiliki provider, dibuat sekali, dibuang otomatis saat widget hilang |
| `value: sudahAdaObjek` | Objek sudah dibuat di tempat lain, provider hanya menyalurkan |

Karena `AppProvider` hanya dipakai di sini dan tidak ada yang perlu mengaksesnya dari luar, `create` lebih tepat. Provider akan memanggil `dispose()` pada objek saat widget dihapus, jadi tidak ada kebocoran.

**5. Posisi `ChangeNotifierProvider` di atas `MaterialApp`**

Ini penting. Kalau diletakkan **di dalam** `MaterialApp`, misalnya di `home:`, maka provider hanya bisa diakses oleh halaman itu, bukan oleh route lain. Dengan meletakkannya di atas, semua halaman dan dialog yang dibuka nanti tetap bisa mengakses provider yang sama.

**6. `MaterialApp`**

| Properti | Nilai | Arti |
| :--- | :--- | :--- |
| `title` | `"MCS BAB 8"` | Nama aplikasi untuk task switcher Android dan judul tab web |
| `theme` | `ThemeData(...)` | Kumpulan warna, font, dan bentuk default |
| `debugShowCheckedModeBanner` | `false` | Menghilangkan pita merah "DEBUG" di pojok kanan atas |
| `home` | `const HomePage()` | Halaman pertama yang ditampilkan |

**7. `ThemeData(primarySwatch: Colors.blue, useMaterial3: true)`**

- **`primarySwatch`**: palet warna utama. Dipakai untuk AppBar, tombol, dan elemen Material lainnya yang tidak diberi warna eksplisit.
- **`useMaterial3: true`**: memakai desain Material 3, generasi terbaru panduan desain Google. Efeknya: bentuk tombol lebih membulat, warna permukaan berbeda, dan beberapa widget punya tampilan baru.

**Catatan:** `primarySwatch` adalah cara lama. Di Material 3, cara yang disarankan adalah `ColorScheme.fromSeed(seedColor: Colors.blue)`. Keduanya masih sah dan tidak menimbulkan error. Saya mempertahankan `primarySwatch` karena itu yang ada di kode aslinya.

**8. Kenapa `debugShowCheckedModeBanner: false`**

Pita merah itu hanya penanda bahwa aplikasi dijalankan dalam mode debug. Untuk demo dan screenshot, pita itu mengganggu. Mematikannya tidak mengubah perilaku aplikasi, hanya tampilan.

**9. Apa yang terjadi saat aplikasi dibuka, urutannya**

```text
1. Dart memanggil main()
2. runApp(const MyApp()) dipanggil
3. Flutter membangun MyApp
4. ChangeNotifierProvider membuat AppProvider (sekali)
5. MaterialApp dibuat, tema diterapkan
6. HomePage dibuat sebagai halaman awal
7. _HomePageState dibuat
8. build() pertama HomePage berjalan
9. late final appProvider dihitung: context.read<AppProvider>()
10. late final servoStream dihitung: polling servo dimulai
11. late final uidStream dihitung: polling kartu dimulai
12. StreamBuilder servo dan kartu menampilkan spinner
13. Data pertama datang, spinner berganti teks dan daftar
```

**10. Yang sengaja TIDAK ada di file ini**

| Yang tidak ada | Alasan |
| :--- | :--- |
| `MultiProvider` | Hanya ada satu provider, jadi tidak perlu |
| `routes` atau `onGenerateRoute` | Hanya ada satu halaman |
| `localizationsDelegates` | Aplikasi hanya berbahasa Indonesia dan Inggris sederhana, tidak butuh terjemahan |
| `builder` untuk mengatur ukuran teks | Belum diperlukan |
| `WidgetsFlutterBinding.ensureInitialized()` | Tidak ada operasi sebelum `runApp` |

---

### 6.9. `pubspec.yaml` (Daftar Dependency)

**Tugas**: memberi tahu Flutter nama proyek, versi Dart yang didukung, package apa saja yang dipakai, dan aset apa yang perlu disertakan.

#### KODE (bagian penting saja):
```yaml
name: bab8
description: "A new Flutter project."
publish_to: 'none'
version: 1.0.0+1

environment:
  sdk: ^3.13.5

dependencies:
  flutter:
    sdk: flutter
  cupertino_icons: ^1.0.8
  provider: ^6.1.5+1
  dio: ^5.11.1

dev_dependencies:
  flutter_test:
    sdk: flutter
  flutter_lints: ^6.0.0

flutter:
  uses-material-design: true
```

#### PENJELASAN MENDETAIL:

**1. `name: bab8`**

Nama package. Nilai ini menentukan cara import di seluruh proyek:

```dart
import 'package:bab8/models/servo_status_model.dart';
```

Kalau `name` diubah menjadi `servo_app`, semua import `package:bab8/...` harus ikut diubah, atau kode tidak akan dikompilasi. Nama ini juga dipakai sebagai nama aplikasi default di beberapa platform.

**2. `version: 1.0.0+1`**

| Bagian | Arti |
| :--- | :--- |
| `1.0.0` | Versi aplikasi yang dilihat user (`versionName` di Android, `CFBundleShortVersionString` di iOS) |
| `+1` | Nomor build (`versionCode` di Android, `CFBundleVersion` di iOS) |

Nomor build harus **selalu naik** setiap kali mengunggah ke Play Store. Versi yang sama dengan build yang sama akan ditolak.

**3. `environment: sdk: ^3.13.5`**

Menentukan versi Dart minimum. Tanda `^` berarti "3.13.5 atau lebih baru, tetapi masih di bawah 4.0.0". Kalau `flutter pub get` dijalankan dengan Dart yang lebih lama, prosesnya berhenti dengan pesan yang jelas, alih-alih gagal dengan error aneh di tengah kompilasi.

**4. `dependencies` vs `dev_dependencies`**

| Bagian | Isi | Ikut masuk aplikasi jadi? |
| :--- | :--- | :--- |
| `dependencies` | `provider`, `dio`, `cupertino_icons` | Ya |
| `dev_dependencies` | `flutter_test`, `flutter_lints` | Tidak, hanya untuk pengembangan |

`flutter_lints` hanya berisi aturan pemeriksaan kode. `flutter_test` hanya dipakai saat menjalankan `flutter test`. Keduanya tidak menambah ukuran aplikasi.

**5. `provider: ^6.1.5+1`**

Package yang menyediakan `ChangeNotifierProvider` dan `context.read<T>()`. Tanpa ini, `main.dart` dan `home_page.dart` tidak bisa dikompilasi.

**Kenapa tidak menulis sendiri?** Pola *inherited widget* bisa ditulis manual, tetapi butuh sekitar 50 baris dan mudah salah pada bagian `updateShouldNotify`. Package ini sudah teruji dan menjadi standar komunitas.

**6. `dio: ^5.11.1`**

Klien HTTP. Dipakai di kedua file `services/`.

**Kenapa bukan `http`?** Sudah dijelaskan di bagian 6.3: `Dio` menangani JSON otomatis dan memberi error yang lebih jelas. Kekurangannya, `Dio` lebih besar dari `http`, tetapi untuk aplikasi ini selisihnya tidak berarti.

**7. `cupertino_icons: ^1.0.8`**

Kumpulan ikon gaya iOS. Saat ini **tidak dipakai** di kode mana pun. Package ini dibawa template Flutter sejak awal. Boleh dihapus dari `pubspec.yaml`, dan aplikasi tetap berjalan. Saya membiarkannya karena menghapusnya tidak memberi manfaat nyata, dan struktur proyek tidak boleh diubah.

**8. `uses-material-design: true`**

Menyertakan font ikon Material ke dalam build. Tanpa baris ini, `Icons.delete` dan ikon lain akan tampil sebagai kotak kosong, meskipun kodenya benar.

**9. Bagian yang dikomentari**

Sepertiga isi `pubspec.yaml` adalah komentar bawaan template: penjelasan tentang aset, font, dan cara publish. Komentar tidak memengaruhi build sama sekali. Saya membiarkannya karena itu bagian dari template dan menghapusnya tidak mengubah perilaku.

**10. Cara menambah package baru**

```bash
flutter pub add nama_package
```

Perintah ini menambahkan baris ke `pubspec.yaml` dan menjalankan `pub get` sekaligus. Setelah itu, import di kode:

```dart
import 'package:nama_package/nama_package.dart';
```

**11. Kalau `flutter pub get` gagal**

| Pesan | Arti | Perbaikan |
| :--- | :--- | :--- |
| `version solving failed` | Ada package yang minta versi Dart atau package lain yang bentrok | Jalankan `flutter pub upgrade --major-versions` |
| `Because bab8 depends on ... which doesn't exist` | Nama package salah tulis | Periksa ejaan di `pubspec.yaml` |
| `Got socket error trying to find package` | Tidak ada koneksi internet | Sambungkan internet, lalu ulangi |
| `The current Dart SDK version is ...` | Dart terlalu lama | Perbarui Flutter dengan `flutter upgrade` |

---

### 6.10. `test/widget_test.dart` (Test Bawaan Template)

**Tugas**: seharusnya menguji aplikasi. Kenyataannya, file ini masih berisi test template counter yang **tidak cocok** dengan aplikasi ini.

#### KODE:
```dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:bab8/main.dart';

void main() {
  testWidgets('Counter increments smoke test', (WidgetTester tester) async {
    await tester.pumpWidget(const MyApp());

    expect(find.text('0'), findsOneWidget);
    expect(find.text('1'), findsNothing);

    await tester.tap(find.byIcon(Icons.add));
    await tester.pump();

    expect(find.text('0'), findsNothing);
    expect(find.text('1'), findsOneWidget);
  });
}
```

#### PENJELASAN MENDETAIL:

**1. Kenapa test ini gagal**

`MyApp` membuka `HomePage`, yang **tidak punya counter** dan **tidak punya tombol `+`**. Test ini mengharapkan:

- Ada teks `'0'` di layar.
- Ada ikon `Icons.add`.

Keduanya tidak ada. Hasil `flutter test`:

```text
Expected: exactly one matching node in the widget tree
  Actual: _TextFinder:<zero widgets with text "0" ...>
```

**2. Kenapa ini tidak terlihat saat `flutter run`**

Test tidak dijalankan saat aplikasi berjalan. `flutter analyze` juga tidak memeriksa isi test, hanya sintaks dan aturan lint. Jadi aplikasi bisa berjalan normal sementara test-nya merah.

**3. Masalah kedua: test ini akan mencoba menghubungi server**

`pumpWidget(const MyApp())` membuat `HomePage`, yang langsung membuat dua stream polling. Di lingkungan test, tidak ada `http://localhost:50001`, jadi stream akan error. Itu tidak langsung menggagalkan test, tetapi menghasilkan log error yang membingungkan.

**4. Perbaikan minimal agar test lulus**

Ganti isi test dengan pemeriksaan yang benar-benar ada di layar:

```dart
import 'package:bab8/main.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('Judul aplikasi tampil', (tester) async {
    await tester.pumpWidget(const MyApp());
    await tester.pump();

    expect(find.text('Flutter Servo & Cards Control'), findsOneWidget);
    expect(find.text('Card ID Register:'), findsOneWidget);
  });
}
```

**Catatan penting:** test ini tetap akan memicu request jaringan. Untuk test yang bersih, `AppProvider` perlu bisa menerima service tiruan (dependency injection), atau gunakan `mockito`. Itu perubahan arsitektur, bukan sekadar edit test, jadi saya tidak menerapkannya.

**5. Cara menjalankan test**

```bash
flutter test
```

Kalau hanya ingin memeriksa kode tanpa menjalankan test:

```bash
flutter analyze lib
```

Perintah kedua itulah yang saya pakai untuk memastikan `lib/` bersih. Hasilnya: `No issues found!`.

---
## ⚙️ 7. Cara Menjalankan Seluruh Sistem

Aplikasi Flutter tidak berguna sendirian. Dia butuh dua backend dan satu database yang hidup. Urutannya penting.

### 7.1 Urutan yang Benar

```text
1. Nyalakan PostgreSQL (port 5432)
2. Jalankan testbab6  -> http://127.0.0.1:55000  (database mcsbab6)
3. Jalankan testbab7  -> http://127.0.0.1:50001  (database testbab7)
4. Samakan dua URL di lib/services/ dengan port di atas
5. Uji kedua backend dengan curl atau browser
6. Baru jalankan Flutter
```

**Kenapa urutannya begitu?** Karena Flutter langsung melakukan polling begitu halaman dibuka. Kalau backend belum siap, stream akan error pada putaran pertama, dan (seperti dijelaskan di 6.5) stream itu berhenti permanen. Kamu harus me-restart aplikasi setelah backend hidup.

**Langkah 4 tidak boleh dilewat.** Kode Flutter sekarang menembak `:50000` untuk kartu dan `:55000` untuk servo, sedangkan backend berjalan di `:55000` dan `:50001`. Tanpa langkah ini, aplikasi akan menampilkan pesan error walaupun kedua server hidup.

### 7.2 Perintah per Komponen

Tiga komponen di bawah dijalankan di **tiga terminal terpisah**. Backend Go ada di folder proyeknya masing-masing, di luar folder `bab8`.

**Langkah 1: PostgreSQL**

Pastikan service berjalan. Di Windows, cek lewat `services.msc` dan cari `postgresql-x64-*`. Database yang dibutuhkan: `mcsbab6` dan `testbab7`.

**Langkah 2: backend kartu**

```bash
cd testbab6
go run main.go
```

Harus muncul log bahwa server berjalan di `:55000`.

**Langkah 3: backend servo**

```bash
cd testbab7
go run main.go
```

Harus muncul log bahwa server berjalan di `:50001`.

> Kalau `go run` gagal atau `curl` menghasilkan bentuk JSON yang tidak cocok dengan model (misalnya kunci `ID` bukan `id`), itu masalah proyek backend, bukan bab8. Perbaiki di proyek Go masing-masing sebelum melanjutkan.

**Langkah 4: uji backend**

```bash
curl http://127.0.0.1:55000/cards
curl http://127.0.0.1:50001/servo/status
```

Kalau keduanya mengembalikan JSON berisi `result`, backend siap. Kalau tidak, jangan lanjut ke Flutter: masalahnya bukan di Flutter.

**Langkah 5: Flutter**

```bash
cd bab8
flutter pub get
flutter run -d chrome
```

`-d chrome` menjalankan di browser. Pilihan lain: `-d windows`, atau `-d <id-perangkat>` untuk HP.

### 7.3 Tabel Port dan Alamat

| Komponen | Port backend | Alamat di kode Flutter | Database |
| :--- | :--- | :--- | :--- |
| PostgreSQL | `5432` | tidak diakses langsung | `mcsbab6`, `testbab7` |
| `testbab6` (kartu) | `55000` | `http://127.0.0.1:50000` (belum cocok) | `mcsbab6` |
| `testbab7` (servo) | `50001` | `http://127.0.0.1:55000` (belum cocok) | `testbab7` |

**Kenapa port HTTP harus berbeda, sedangkan port database boleh sama?**

Port adalah pintu masuk **proses**, bukan data. Satu proses hanya bisa memakai satu port pada satu waktu. PostgreSQL adalah satu proses yang melayani banyak database, jadi satu port `5432` cukup untuk `mcsbab6` dan `testbab7` sekaligus. Database dipilih lewat parameter `dbname`, bukan lewat nomor port.

Dua server Go adalah dua proses berbeda, jadi mereka butuh dua port berbeda.

### 7.4 Kalau Dijalankan di Perangkat Fisik

`localhost` di HP menunjuk ke HP itu sendiri, bukan ke PC. Ganti alamat di dua file service:

| File | Baris | Ganti menjadi |
| :--- | :--- | :--- |
| `lib/services/servo_api_services.dart` | `servoControllerUrl` | `http://192.168.x.x:50001` |
| `lib/services/card_api_services.dart` | `cardControllerUrl` | `http://192.168.x.x:55000` |

Ganti `192.168.x.x` dengan IP LAN PC. Cek dengan `ipconfig` di Windows. Pastikan HP dan PC berada di jaringan yang sama, dan firewall Windows mengizinkan koneksi masuk ke kedua port itu.

### 7.5 Kalau Dijalankan di Emulator Android

Gunakan `10.0.2.2`, bukan `localhost`:

```dart
final servoControllerUrl = "http://10.0.2.2:50001";
final cardControllerUrl = "http://10.0.2.2:55000";
```

Alasannya: `10.0.2.2` adalah alamat khusus yang disediakan emulator Android untuk menunjuk ke PC host. `localhost` di dalam emulator adalah emulator itu sendiri.

### 7.6 Yang Perlu Ditambahkan untuk Android Fisik

`android/app/src/main/AndroidManifest.xml` saat ini **belum** punya dua hal berikut:

```xml
<uses-permission android:name="android.permission.INTERNET" />
```

dan, di dalam tag `<application>`:

```xml
android:usesCleartextTraffic="true"
```

Tanpa yang pertama, semua request HTTP gagal. Tanpa yang kedua, Android 9 ke atas memblokir HTTP biasa (bukan HTTPS) dengan pesan:

```text
CLEARTEXT communication to 192.168.x.x not permitted by network security policy
```

Untuk Chrome dan Windows, dua hal ini tidak diperlukan. Saya belum menambahkannya karena target demo proyek ini adalah desktop dan web.

---

## 🔧 8. Pemecahan Masalah (Troubleshooting)

### 8.1 Tabel Gejala dan Penyebab

| Gejala di layar | Kemungkinan penyebab | Cara memastikan |
| :--- | :--- | :--- |
| Teks `[ERROR]: Failed to get servo status: ...` | `testbab7` mati, port salah, atau URL di service tidak cocok | `curl http://127.0.0.1:50001/servo/status` |
| Teks `[ERROR]: Connection Error. Failed to get ID` | `testbab6` mati, port salah, atau URL di service tidak cocok | `curl http://127.0.0.1:55000/cards` |
| Semua request error padahal kedua server hidup | URL di `lib/services/` tidak cocok dengan port backend (kode: kartu `50000`, servo `55000`) | `curl` port backend, lalu baca dua file `services/` |
| Spinner tidak berhenti | Belum ada respons, atau respons tidak sesuai bentuk model | Lihat tab Network di DevTools |
| Teks `Servo status: no data` | Tabel `servo` kosong, `result` berisi `[]` | `SELECT * FROM servo;` |
| `type 'Null' is not a subtype of type 'List<dynamic>'` | Backend mengirim `"result": null` | Cek respons curl |
| `type 'String' is not a subtype of type 'int'` | Kolom dikirim sebagai teks padahal model minta angka | Cek tag JSON di entity Go |
| `HandshakeException: WRONG_VERSION_NUMBER` | URL memakai `https://` padahal server HTTP | Periksa baris URL di service |
| Layar putih, tidak ada apa pun | Error saat build, bukan saat request | Lihat konsol `flutter run` |
| Tombol ditekan, status tidak berubah | `PUT` gagal, atau polling sudah mati | Lihat log backend, restart aplikasi |

### 8.2 Urutan Pemeriksaan yang Efisien

Saat ada masalah, periksa dari lapisan paling bawah ke atas. Ini menghemat waktu karena kamu tidak menebak.

```text
1. Apakah PostgreSQL hidup?
      -> coba: psql -U postgres -d testbab7 -c "select 1"
2. Apakah kedua server Go hidup?
      -> coba: curl kedua endpoint
3. Apakah respons JSON bentuknya benar?
      -> lihat isi respons, cocokkan dengan model
4. Apakah URL di Flutter menunjuk alamat yang benar?
      -> baca dua file services/
5. Apakah Flutter menampilkan error yang sama?
      -> lihat konsol flutter run
```

**Prinsipnya:** kalau `curl` berhasil tetapi Flutter gagal, masalahnya pasti di Flutter (alamat, parsing, atau tipe data). Kalau `curl` gagal, jangan sentuh Flutter sama sekali.

### 8.3 Empat Kesalahan yang Paling Sering Terjadi di Proyek Ini

**1. Port di `lib/services/` tidak cocok dengan backend**

Ini yang paling sering terjadi pada kode sekarang. `card_api_services.dart` menembak `:50000`, padahal `testbab6` berjalan di `:55000`. `servo_api_services.dart` menembak `:55000`, padahal `testbab7` berjalan di `:50001`. Gejalanya persis sama dengan "server mati": error koneksi, padahal `curl` ke port yang benar berhasil. Periksa dua file itu lebih dulu sebelum menuduh backend.

**2. `https://` alih-alih `http://`**

Backend Gin dijalankan dengan `.Run(":50001")` tanpa sertifikat. Itu berarti HTTP biasa. Versi lama file service memakai `https://`, dan itulah penyebab paling umum layar menampilkan error koneksi.

**3. `localhost` di emulator atau HP**

Sudah dijelaskan di 7.4 dan 7.5. Ini kesalahan yang sangat umum dan gejalanya sama persis dengan "server mati".

**4. Backend belum dijalankan ulang setelah diubah**

`go run main.go` mengompilasi ulang setiap kali dijalankan, tetapi kalau proses lama masih hidup di port yang sama, proses baru akan gagal start dengan:

```text
listen tcp :55000: bind: Only one usage of each socket address
```

Matikan proses lama dulu, baru jalankan yang baru.

---

## 📝 9. Catatan Kondisi Kode Saat Ini

Bagian ini merangkum keadaan `lib/` apa adanya, supaya kamu tahu mana yang sudah rapi dan mana yang masih perlu disesuaikan. Isinya bukan daftar "perbaikan yang sudah dilakukan", melainkan potret file yang sekarang ada.

### 9.1 Ringkasan Kondisi per File

| File | Kondisi sekarang | Catatan |
| :--- | :--- | :--- |
| `services/servo_api_services.dart` | `servoControllerUrl = "http://127.0.0.1:55000"` | Backend `testbab7` berjalan di `:50001`, jadi belum cocok |
| `services/card_api_services.dart` | `cardControllerUrl = "http://127.0.0.1:50000"` | Backend `testbab6` berjalan di `:55000`, jadi belum cocok |
| `models/servo_status_model.dart` | `dart:convert`, dua fungsi generator, dan `toJson()` masih ada | Tidak dipanggil dari `lib/`; tidak mengganggu |
| `models/card_bridge_model.dart` | `dart:convert`, dua fungsi generator, dan `toJson()` masih ada | Sama, tidak dipanggil |
| `provider/app_provider.dart` | `yield` ada, service disimpan sebagai field `final`, tipe `Stream<T>` lengkap, tanpa `notifyListeners()` | Sudah sesuai pola yang dijelaskan di 6.5 |
| `widget/custom_servo_button.dart` | Semua field `final`, callback `VoidCallback`, helper `_button()` | Sudah sesuai pola yang dijelaskan di 6.6 |
| `screens/home_page.dart` | Stream disimpan di `late final`, ada cek `cards.isEmpty` dan `servo.isEmpty`, error menyertakan `snapshot.error` | Tidak ada lagi akses `result[0]` tanpa pengecekan |
| `main.dart` | `ChangeNotifierProvider` di atas `MaterialApp`, `HomePage` sebagai `home` | Sudah sesuai |
| `test/widget_test.dart` | Masih test counter bawaan template | `flutter test` gagal |

**Yang tidak diubah:** nama folder, nama file, nama class, nama method, nama field, struktur widget, dan warna.

### 9.2 Yang Masih Diketahui Belum Diperbaiki

Jujur, ada beberapa hal yang masih tersisa:

| Hal | Dampak | Tingkat kepentingan |
| :--- | :--- | :--- |
| URL di dua file `services/` belum cocok dengan port backend | Aplikasi error koneksi walau server hidup | Tinggi |
| `test/widget_test.dart` masih test counter | `flutter test` gagal | Sedang |
| `AndroidManifest.xml` tanpa izin INTERNET | Aplikasi tidak bisa request di Android | Tinggi kalau targetnya HP |
| `AndroidManifest.xml` tanpa `usesCleartextTraffic` | HTTP diblokir di Android 9+ | Tinggi kalau targetnya HP |
| Stream berhenti permanen setelah satu error | Harus restart aplikasi | Sedang |
| Teks putih di `#FF6500` kontras 2.9:1 | Sulit dibaca sebagian orang | Rendah untuk demo |
| Tidak ada konfirmasi hapus | Salah tekan berarti data hilang | Sedang |
| Kegagalan `PUT`/`DELETE` tidak terlihat user | User menekan berulang tanpa tahu | Sedang |
| Tabel `card` tanpa PRIMARY KEY, berisi data aneh | Duplikat bisa masuk | Rendah |
| Fungsi generator dan `toJson()` di model tidak terpakai | Menambah isi file tanpa manfaat | Rendah |

Semuanya sudah dijelaskan di bagian file masing-masing, lengkap dengan cara memperbaikinya kalau kamu ingin melanjutkan.

---

## 🎯 10. Ringkasan Akhir

### 10.1 Satu Kalimat per File

| File | Satu kalimat |
| :--- | :--- |
| `main.dart` | Menyalakan aplikasi, menyediakan `AppProvider`, membuka `HomePage` |
| `models/servo_status_model.dart` | Menerjemahkan JSON servo menjadi objek Dart |
| `models/card_bridge_model.dart` | Menerjemahkan JSON kartu menjadi objek Dart |
| `services/servo_api_services.dart` | Satu-satunya tempat yang tahu alamat backend servo |
| `services/card_api_services.dart` | Satu-satunya tempat yang tahu alamat backend kartu |
| `provider/app_provider.dart` | Mengatur polling, menyimpan data, meneruskan perintah |
| `widget/custom_servo_button.dart` | Dua tombol yang bisa dipakai ulang dengan label dan warna dari luar |
| `screens/home_page.dart` | Menyusun semua bagian tampilan dan menampilkan data dari stream |
| `pubspec.yaml` | Daftar package yang dipakai |
| `test/widget_test.dart` | Test bawaan yang belum disesuaikan |

### 10.2 Alur Satu Arah yang Perlu Diingat

```text
Service (Dio) menerima JSON
    -> Model.fromJson
        -> Provider (polling, cache)
            -> StreamBuilder (snapshot)
                -> Widget (Text, ListView)
```

Setiap lapisan hanya tahu lapisan di sebelahnya. Itulah sebabnya mengubah port hanya perlu satu baris, dan mengubah warna tombol tidak menyentuh kode HTTP sama sekali.

### 10.3 Tiga Hal yang Paling Layak Diingat

**1. `yield` adalah nyawa sebuah stream.**

Stream tanpa `yield` berjalan diam-diam, tidak mengirim apa pun, dan tidak memberi error. Ini bug paling sulit dicari karena semuanya terlihat benar.

**2. Stream harus dibuat di `State`, bukan di `build()`.**

Kalau dibuat di `build()`, setiap rebuild memulai polling baru dan meninggalkan polling lama berjalan. Gejalanya bukan crash, melainkan server yang tiba-tiba sibuk dan data yang tampak melompat-lompat.

**3. Tampilan mengikuti server, bukan tebakan lokal.**

Setelah tombol ditekan, layar tidak langsung berubah. Perubahan datang dari polling berikutnya yang membaca nilai sebenarnya di database. Ini desain yang benar: kalau perintah gagal, layar tidak akan berbohong.

### 10.4 Langkah Belajar Berikutnya

Kalau kamu ingin memperdalam, urutan yang masuk akal:

1. Perbaiki `test/widget_test.dart` agar sesuai aplikasi. Ini melatih pemahaman widget tree tanpa menyentuh logika bisnis.
2. Tambahkan penanganan error pada `onPressed`, dengan `SnackBar`. Ini melatih `async` dan `context.mounted`.
3. Tambahkan konfirmasi hapus dengan `AlertDialog`. Ini melatih navigasi dan nilai balik dialog.
4. Tambahkan form pendaftaran kartu (`POST /card/input/:id`). Ini melatih `TextField`, validasi, dan method POST di service.
5. Ganti polling dengan WebSocket kalau butuh pembaruan instan. Ini perubahan besar, dan sebaiknya dilakukan setelah empat langkah di atas nyaman.

---

## 📚 11. Rujukan Silang

| Dokumen | Isi |
| :--- | :--- |
| `README.md` (dokumen ini) | Aplikasi Flutter `bab8`, seluruh isi `lib/` |
| README proyek `testbab6` | Backend kartu RFID: Go, Gin, PostgreSQL, port `55000` |
| README proyek `testbab7` | Backend servo: Go, Gin, PostgreSQL, port `50001` |

Kalau kamu bingung soal bentuk JSON, endpoint, atau perilaku server, jawabannya ada di dua README backend. Dokumen ini sengaja tidak mengulang detail backend, hanya menjelaskan bagian yang bersinggungan langsung dengan Flutter.
