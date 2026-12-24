#!/bin/zsh -f
# BSrE Client untuk Terminal macOS. Akun API hanya berlaku di memori untuk server aktif.
emulate -R zsh
unsetopt XTRACE VERBOSE
setopt PIPE_FAIL TYPESET_SILENT
export PATH=/usr/bin:/bin:/usr/sbin:/sbin
umask 077
ulimit -c 0 2>/dev/null
[[ -t 0 && -t 1 ]] || { print 'Buka file ini di Terminal macOS.'; exit 1; }

hijau='' merah='' kuning='' tebal='' normal=''
if [[ ${TERM:-dumb} != dumb && -z ${NO_COLOR-} ]]; then
  hijau=$'\033[1;32m'; merah=$'\033[1;31m'; kuning=$'\033[1;33m'
  tebal=$'\033[1m'; normal=$'\033[0m'
fi
lingkungan='' server='' tindakan='' layar=env
# Hapus atribut ekspor jika ada variabel bernama sama dari shell pemanggil.
unset sesi_server sesi_akun sesi_sandi jawaban
tty_awal=''
hapus_sesi() {
  unset sesi_server sesi_akun sesi_sandi jawaban
}
garis='===================================================='
kotak() {
  local judul="$1" warna="$2"
  local kiri=$(( (48 - ${#judul}) / 2 ))
  local kanan=$(( 48 - kiri - ${#judul} ))
  printf '\n%s%s\n==%*s%s%*s==\n%s%s\n\n' "$warna" "$garis" "$kiri" '' "$judul" "$kanan" '' "$garis" "$normal"
}
judul() {
  local warna=$kuning
  [[ $lingkungan == PROD ]] && warna=$hijau
  printf '\n%sBSrE  /  eSign Client%s\n' "$tebal" "$normal"
  if [[ -n $server ]]; then
    printf '%s[%s]%s   http://%s\n' "$warna" "$lingkungan" "$normal" "$server"
  fi
  printf '%s\n%s%s%s\n\n' "$garis" "$tebal" "$1" "$normal"
}
# Hanya pesan diagnostik. Jangan salin request, objek pengguna, atau isi PDF ke Terminal.
pesan_server() {
  osascript -l JavaScript -e '
    ObjC.import("Foundation");
    function run(argv) {
      var raw=ObjC.unwrap($.NSString.stringWithContentsOfFileEncodingError(argv[0], $.NSUTF8StringEncoding, null));
      if(typeof raw!=="string" || !raw.trim()) return "";
      var messages=[], codes=[], data, plain=false;
      function add(value, isCode) {
        if(typeof value!=="string" && typeof value!=="number") return;
        var v=String(value).trim();
        if(!v || /^%PDF-|^data:.*base64,/i.test(v)) return;
        v=v.replace(/[\x00-\x09\x0b-\x1f\x7f-\x9f\u202a-\u202e\u2066-\u2069]/g," ")
           .replace(/\b(Basic|Bearer)\s+[A-Za-z0-9+._~\/=\-]{8,}/gi,"$1 ********")
           .replace(/\b(authorization|access[_ -]?token|refresh[_ -]?token|token|api[_ -]?key|password|passphrase|username|client_secret)\s*[=:]\s*([^\n,;&]+)/gi,function(whole,label,val){
             if(/^(salah|tidak (valid|sesuai|benar|ditemukan)|wajib diisi|tidak boleh kosong|invalid|incorrect|required|is required|must not be blank)[.!\s]*$/i.test(val.trim())) return whole;
             return label+"=********";
           })
           .replace(/\b[0-9]{16}\b/g,"****************")
           .replace(/[A-Za-z0-9+\/_=-]{160,}/g,"[data panjang disamarkan]");
        var list=isCode?codes:messages;
        if(list.indexOf(v)<0) list.push(v);
      }
      function walk(value,depth,allowText,validation) {
        if(depth>7 || messages.length>30 || value==null) return;
        if(Array.isArray(value)) {
          value.slice(0,32).forEach(function(el){walk(el,depth+1,allowText,validation);});
          return;
        }
        if(typeof value!=="object") {
          if(allowText) {
            if(typeof value==="string" && /^\s*[\[{]/.test(value)) {
              try {var decoded=JSON.parse(value);walk(decoded,depth+1,true,validation);return;} catch(ignore) {return;}
            }
            add(value,false);
          }
          return;
        }
        Object.keys(value).slice(0,100).forEach(function(k){
          var key=k.toLowerCase().replace(/[_-]/g,""), v=value[k];
          if(/^(message|messages|msg|pesan|keterangan|error|errormessage|errordescription|description|detail|details|reason|defaultmessage|title|cause|responsemessage|statusmessage|exceptionmessage|pesanerror|pesankesalahan|faultstring)$/.test(key)) {
            walk(v,depth+1,true,false);
          } else if(/^(errors|validationerrors|violations|fielderrors)$/.test(key)) {
            walk(v,depth+1,true,true);
          } else if(/^(data|result|response|body|meta|payload)$/.test(key) && typeof v==="object") {
            walk(v,depth+1,false,false);
          } else if(/^(errorcode|code|statuscode|kode|kodeerror)$/.test(key)) {
            add(v,true);
          } else if(validation && (Array.isArray(v) || typeof v==="object" || /^(nik|passphrase|file|pdf|username|password)$/.test(key))) {
            walk(v,depth+1,true,false);
          }
        });
      }
      try {data=JSON.parse(raw);} catch(ignore) {plain=true;}
      if(!plain) walk(data,0,true,false);
      else if(!/^\s*[\[{]/.test(raw)) {
        var t=raw.trim();
        if(/^<(?:!doctype|html|body|head|h[1-6]|p\b|title\b)/i.test(t)) {
          t=t.replace(/<(script|style)\b[^>]*>[\s\S]*?<\/\1\s*>/gi," ")
             .replace(/<[^>]*>/g," ").replace(/\s+/g," ").trim();
        }
        add(t,false);
      }
      if(messages.length) return messages.join("\n");
      if(codes.length) return "Kode API    "+codes.join(", ");
      return "";
    }' "$respons" 2>/dev/null
}
tampilkan_pesan() {
  local asli rahasia
  [[ -n ${respons-} && -n ${kode-} && $kode != 000 ]] || return 0
  printf '\n%sPesan asli BSrE%s\n' "$tebal" "$normal"
  if [[ ! -s $respons ]]; then
    print 'Server tidak mengirim isi respons.'
    return 0
  fi
  asli=$(pesan_server) || asli=''
  if [[ -z $asli ]]; then
    print 'Tidak ada pesan yang dapat dibaca dari respons server.'
    return 0
  fi
  for rahasia in "$b_frasa" "$sesi_sandi" "$b_nik" "$sesi_akun"; do
    if [[ -n $rahasia ]]; then asli=${asli//"$rahasia"/********}; fi
  done
  if (( ${#asli} > 4096 )); then
    printf '%s\n[Pesan dipotong setelah 4096 karakter.]\n' "${asli[1,4096]}"
  else
    print -r -- "$asli"
  fi
}
gagal() {
  kotak 'PROSES GAGAL' "$merah"
  print -r -- "$1"
  tampilkan_pesan
  exit 1
}
batal() {
  print -r -- "${kuning}Dibatalkan. Tidak ada permintaan yang dikirim.${normal}"
  exit 0
}
jalur() {
  route -n get "$server" 2>/dev/null | awk '/interface:/{print $2}'
}
pulihkan() {
  if [[ -n $tty_awal ]]; then
    stty "$tty_awal" </dev/tty 2>/dev/null
    tty_awal=''
  fi
}
bersihkan() {
  pulihkan
  unset b_nik b_frasa jawaban
  if [[ -n $kerja && -d $kerja ]]; then
    if [[ $pertahankan == 1 ]]; then
      printf 'Periksa hasil di folder ini sebelum mengulang signing\n%s\n' "${(V)kerja}"
    else
      rm -f "$kerja/respons.json" "$kerja/hasil.pdf"
      rmdir "$kerja" 2>/dev/null || :
    fi
  fi
}
# Karakter dibaca satu per satu tanpa echo asli. Ctrl+U mengosongkan isian.
baca_rahasia() {
  local tombol=''
  jawaban=''
  tty_awal=$(stty -g </dev/tty) || return 1
  stty -echo -icanon -ixon -isig min 1 time 0 </dev/tty || return 1
  printf '%s' "$1"
  while true; do
    if ! IFS= read -rsk 1 tombol; then pulihkan; return 1; fi
    case "$tombol" in
      $'\n'|$'\r') break ;;
      $'\003'|$'\004'|$'\033') pulihkan; print; return 1 ;;
      $'\177'|$'\010')
        if [[ -n $jawaban ]]; then
          jawaban=${jawaban[1,-2]}
          printf '\b \b'
        fi ;;
      $'\025')
        while [[ -n $jawaban ]]; do
          jawaban=${jawaban[1,-2]}
          printf '\b \b'
        done ;;
      [[:cntrl:]]) printf '\a' ;;
      *) jawaban+="$tombol"; printf '*' ;;
    esac
  done
  pulihkan
  print
}

# Gunakan pipa untuk konfigurasi curl. Rahasia tidak masuk argumen proses.
opsi_curl() {
  local nilai="$2"
  nilai=${nilai//\\/\\\\}
  nilai=${nilai//\"/\\\"}
  printf '%s = "%s"\n' "$1" "$nilai"
}
konfigurasi() {
  opsi_curl user "$sesi_akun:$sesi_sandi"
  if [[ $tindakan == sign ]]; then
    opsi_curl form-string "nik=$b_nik"
    opsi_curl form-string "passphrase=$b_frasa"
  else
    opsi_curl url "http://$server/api/user/status/$b_nik"
  fi
}
siapkan_sesi() {
  [[ -n $server && $sesi_server == "$server" && -n $sesi_akun && -n $sesi_sandi ]] && return 0
  hapus_sesi
  judul 'AKUN API'
  print 'Akun dipakai untuk cek user dan signing selama sesi ini.'
  print 'Backspace menghapus satu karakter. Ctrl+U mengosongkan isian.'
  print
  while true; do
    IFS= read -r 'sesi_akun?Username API       ' || return 1
    if [[ -z ${sesi_akun//[[:space:]]/} ]]; then
      print 'Username API wajib diisi.'
    elif [[ $sesi_akun == *:* || $sesi_akun == *[[:cntrl:]]* ]]; then
      print 'Username API tidak valid. Masukkan kembali.'
    else
      break
    fi
  done
  while true; do
    baca_rahasia 'Password API       ' || return 1
    if [[ -n $jawaban ]]; then sesi_sandi=$jawaban; break; fi
    print 'Password API wajib diisi.'
  done
  unset jawaban
  sesi_server=$server
  return 0
}
input_pengguna() {
  local label
  while true; do
    printf -v label '%-19s' "NIK $lingkungan"
    baca_rahasia "$label" || batal
    if [[ $jawaban =~ '^[0-9]{16}$' ]]; then b_nik=$jawaban; break; fi
    print 'NIK harus terdiri dari 16 angka. Masukkan kembali.'
  done
  if [[ $tindakan == sign ]]; then
    while true; do
      printf -v label '%-19s' "Passphrase $lingkungan"
      baca_rahasia "$label" || batal
      if [[ -n $jawaban ]]; then b_frasa=$jawaban; break; fi
      print 'Passphrase wajib diisi.'
    done
  fi
  unset jawaban
}
nama_hasil() {
  local nomor=1
  target="${pdf:r}_signed.pdf"
  while [[ -e $target || -L $target ]]; do
    (( ++nomor ))
    target="${pdf:r}_signed_${nomor}.pdf"
  done
}
pilih_pdf() {
  print 'Pilih satu PDF di jendela pemilih file.'
  pdf=$(osascript -e 'POSIX path of (choose file with prompt "Pilih PDF yang akan ditandatangani" of type {"com.adobe.pdf"})' 2>/dev/null) || batal
  [[ -f $pdf && -r $pdf && -s $pdf ]] || gagal 'PDF kosong atau tidak dapat dibaca.'
  [[ "$(head -c 5 "$pdf")" == '%PDF-' ]] || gagal 'Penanda PDF tidak ditemukan.'
  folder=${pdf:h}
  nama_hasil
  printf '\nDokumen     %s\nFolder      %s\nHasil       %s\nTampilan    Invisible\n\n' "${(V)pdf:t}" "${(V)folder}" "${(V)target:t}"
}
simpan_pdf() {
  local waktu
  pertahankan=1
  if ! plutil -extract base64_signed_file raw -o - "$respons" 2>/dev/null | base64 -D > "$kerja/hasil.pdf" 2>/dev/null ||
     [[ "$(head -c 5 "$kerja/hasil.pdf")" != '%PDF-' ]]; then
    rm -f "$kerja/hasil.pdf"
    pertahankan=0
    periksa_respons
    pertahankan=1
    gagal 'PDF belum dapat diekstrak. Respons disimpan untuk pemeriksaan lokal.'
  fi
  # File sementara berada di volume yang sama. Jangan timpa hasil lain.
  nama_hasil
  if ! mv -n "$kerja/hasil.pdf" "$target" || [[ -e "$kerja/hasil.pdf" || ! -s $target ]]; then
    gagal 'PDF diterima tetapi belum dapat dipindahkan ke nama tujuan.'
  fi
  pertahankan=0
  waktu=$(plutil -extract signing_time raw -o - "$respons" 2>/dev/null) || waktu=''
  kotak 'PROSES SIGNING BERHASIL' "$hijau"
  printf 'Lingkungan    %s\nFile asli     %s\nFile hasil    %s\nLokasi        %s\n' "$lingkungan" "${(V)pdf:t}" "${(V)target:t}" "${(V)folder}"
  if [[ $waktu =~ '^[0-9., ]+(ms|s)$' ]]; then printf 'Waktu         %s\n' "$waktu"; fi
  open -R "$target" 2>/dev/null || :
}
# Deteksi alasan dari isi respons. Jangan tampilkan body mentah atau nilai input.
baca_respons() {
  osascript -l JavaScript -e '
    ObjC.import("Foundation");
    function run(argv) {
      var raw=ObjC.unwrap($.NSString.stringWithContentsOfFileEncodingError(argv[0], $.NSUTF8StringEncoding, null));
      if (typeof raw!=="string" || !raw.trim()) return "UNKNOWN";
      var doc;
      try {doc=JSON.parse(raw);} catch(e) {doc=null;}
      var obj=function(v){return v && typeof v==="object" && !Array.isArray(v)?v:{};};
      var root=obj(doc), data=obj(root.data), user=obj(data.user), details=obj(root.user);
      function text(v) {
        if (!/^(string|number|boolean)$/.test(typeof v)) return "";
        return String(v).replace(/[\x00-\x1f\x7f-\x9f\u202a-\u202e\u2066-\u2069]/g," ").replace(/[0-9]{10,}/g,"****************").trim().slice(0,180);
      }
      function field(sources,keys) {
        for (var i=0;i<sources.length;i++) for (var j=0;j<keys.length;j++) {
          var val=text(sources[i][keys[j]]); if(val) return val;
        }
        return "";
      }
      var groups=[user,data,details,root];
      var state=field(groups,["status_user","user_status","statusUser","userStatus","status_pengguna","statusPengguna","status"]);
      var code=field([data,root],["status_code","statusCode","kode_status","code"]);
      var msg=field([data,root],["message","pesan","keterangan","description"]);
      var parts=[];
      function collect(item,depth) {
        if(depth>5 || parts.length>60) return;
        if(Array.isArray(item)){item.slice(0,12).forEach(function(x){collect(x,depth+1);});return;}
        if(item && typeof item==="object") {
          Object.keys(item).slice(0,60).forEach(function(k){
            if(/^(message|error(_?message|_?description|_?code)?|errors|pesan|keterangan|description|detail|details|reason|status(_?code)?|code|data|user|cause|field|defaultMessage|violations|title|result|validation_errors)$/i.test(k)) collect(item[k],depth+1);
            else if(depth && /^(nik|passphrase|username|password|file|pdf)$/i.test(k)){
              parts.push(k);collect(item[k],depth+1);
            }
          });
        } else if(typeof item==="string"){parts.push(item.slice(0,700));}
      }
      if(doc===null) parts.push(raw.slice(0,3000).replace(/<[^>]*>/g," "));
      else collect(doc,0);
      var s=(parts.join(" ")+" "+state).toLowerCase().replace(/[_-]/g," ").replace(/\s+/g," ").trim();
      var bad=/salah|keliru|tidak (sesuai|valid|benar|cocok|dikenal|sama)|invalid|incorrect|wrong|mismatch|not (match|valid|correct)|does not match|bad credentials|ditolak|tidak tepat/.test(s);
      var nik=/\bnik\b|nomor induk kependudukan/.test(s);
      var pass=/pass\s*(phrase|prase|pharse)|frasa sandi/.test(s);
      var api=/\b(user id api|user api|username|user name|password api|api password|basic auth|kredensial|kredential|credentials?|akun api|client secret|api key)\b/.test(s);
      var missing=/wajib|kosong|required|missing|must not be blank|harus diisi/.test(s);
      var blocked=/terblokir|diblokir|terkunci|locked|blocked|terlalu banyak percobaan/.test(s);
      var unreg=/tidak (ditemukan|terdaftar|dikenal|ada di)|belum terdaftar|not (found|registered)|unregistered|does not exist/.test(s);
      var cert=/sertifikat|certificate/.test(s);
      var pdf=/\b(pdf|file|dokumen|document)\b/.test(s);
      if(blocked) return "LOCKED";
      if(/^(unregistered|not[ _]registered|not[ _]found|belum terdaftar)$/i.test(state) && !bad) return "NOTFOUND";
      if(cert && /dicabut|revok|pencabutan/.test(s)) return "REVOKED";
      if(cert && /kedaluwarsa|kadaluarsa|kadaluwarsa|expired|habis masa berlaku/.test(s)) return "EXPIRED";
      if(cert && /belum (terbit|diterbitkan|memiliki)|tidak (aktif|ditemukan|tersedia)|not (found|issued)|inactive/.test(s)) return "CERT";
      if(pdf && /encrypted|terenkripsi|protected|diproteksi|terproteksi|password pdf|password dokumen/.test(s)) return "PROTECTED";
      if(pdf && /rusak|corrupt|format (file|dokumen)|invalid pdf|pdf (invalid|tidak valid)|bukan (file )?pdf|file tidak valid|gagal membaca/.test(s)) return "PDF";
      if(/nik (atau|dan|or|and|\/) (pass|frasa)|passphrase (atau|dan|or|and|\/) nik/.test(s) && bad) return "AMBIG";
      if(/(nik|pengguna|user|penandatangan) (tidak (ditemukan|terdaftar)|belum terdaftar|not (found|registered))/.test(s) && !api) return "NOTFOUND";
      if(/(pass\s*phrase|frasa sandi)( yang (anda )?(masukkan|dimasukkan))? (salah|tidak (sesuai|valid|benar|cocok)|keliru|invalid|incorrect)/.test(s)) return "PASS";
      if(/nik (salah|keliru|tidak (valid|benar|sesuai)|invalid|incorrect)|invalid nik/.test(s)) return "NIK";
      if((api && (bad || unreg || missing)) || /authentication failed|gagal (melakukan )?(autentikasi|otentikasi)|autentikasi (api )?gagal|invalid client|bad credentials|invalid username or password/.test(s)) return "AUTH";
      if(nik && pass && (bad || missing || unreg)) return "AMBIG";
      if((nik || /\b(user|pengguna|penandatangan)\b/.test(s)) && unreg && !api) return "NOTFOUND";
      if(nik && (bad || missing || /16 (digit|angka)/.test(s))) return "NIK";
      if(pass && missing) return "PASS_EMPTY";
      if(pass && (bad || /gagal|failed|denied/.test(s))) return "PASS";
      if(/access denied|forbidden|tidak memiliki (izin|hak akses)|tidak diizinkan/.test(s)) return "DENIED";
      if(/\bunauthorized\b/.test(s)) return "UNAUTH";
      if(root.base64_signed_file) return "UNREADABLE";
      var flags=[root.success,data.success,root.status,data.status,state,code];
      var failed=flags.some(function(f){return f===false || /^(error|failed|failure|gagal|false|[45][0-9][0-9])$/i.test(String(f));});
      if(failed) return "FAIL";
      if(!state && (root.error || root.errors || root.error_message || root.errorMessage)) return "FAIL";
      var lines=[];
      if(state) lines.push("Status API    "+state);
      if(code) lines.push("Kode API      "+code);
      if(msg && !/password|passphrase|authorization|basic |bearer |username|token|sandi/i.test(msg)) lines.push("Keterangan    "+msg);
      if(!lines.length) return "UNKNOWN";
      return (state?"STATUS":"INFO")+"\n"+lines.join("\n");
    }' "$respons" 2>/dev/null
}
periksa_respons() {
  local hasil jenis
  hasil=$(baca_respons) || hasil=UNKNOWN
  jenis=${hasil%%$'\n'*}
  case $jenis in
    AUTH)
      kotak 'KREDENSIAL API DITOLAK' "$merah"
      print -r -- "Periksa username dan password API untuk $lingkungan."
      tampilkan_pesan
      exit 41 ;;
    PASS) gagal 'Passphrase TTE tidak sesuai. Masukkan passphrase milik penandatangan untuk NIK tersebut.' ;;
    PASS_EMPTY) gagal 'Server tidak menerima passphrase TTE. Periksa isian passphrase.' ;;
    NIK) gagal "NIK tidak valid. Periksa 16 angka NIK untuk $lingkungan." ;;
    NOTFOUND)
      if [[ $kode == 200 && $tindakan == user ]]; then
        kotak 'HASIL CEK STATUS USER' "$kuning"
        print -r -- "Data pengguna tidak ditemukan atau belum terdaftar di $lingkungan. Periksa NIK dan environment."
        tampilkan_pesan
        return 0
      fi
      gagal "Data pengguna tidak ditemukan atau belum terdaftar di $lingkungan. Periksa NIK dan environment." ;;
    AMBIG) gagal 'NIK atau passphrase tidak sesuai. Server tidak membedakan keduanya. Cek status user terlebih dahulu.' ;;
    LOCKED) gagal 'Akses terkunci atau diblokir. Hentikan percobaan dan hubungi verifikator atau pengelola layanan.' ;;
    EXPIRED) gagal 'Masa berlaku sertifikat elektronik sudah habis. Periksa statusnya di AMS.' ;;
    REVOKED) gagal 'Sertifikat elektronik telah dicabut. Periksa statusnya di AMS.' ;;
    CERT) gagal 'Sertifikat elektronik belum tersedia atau tidak aktif. Periksa statusnya di AMS.' ;;
    PROTECTED) gagal 'PDF diproteksi atau terenkripsi. Pilih PDF yang tidak memerlukan password.' ;;
    PDF) gagal 'Server tidak dapat membaca PDF. Periksa format dan kondisi file.' ;;
    DENIED) gagal "Izin akses ditolak. Periksa hak akses akun untuk layanan $lingkungan." ;;
  esac
  if [[ $kode == 401 || $jenis == UNAUTH ]]; then
    kotak 'AUTENTIKASI API DITOLAK' "$merah"
    print "Periksa akun API $lingkungan. Server tidak merinci penyebabnya."
    tampilkan_pesan
    exit 41
  fi
  case $kode in
    200)
      if [[ $tindakan == sign ]]; then
        [[ $jenis == FAIL ]] && gagal 'Server melaporkan kegagalan signing.'
        [[ $jenis != UNREADABLE ]] && gagal 'Respons server tidak memuat PDF hasil signing. Periksa status sebelum mengulang.'
        return 0
      fi
      case $jenis in
        STATUS) kotak 'HASIL CEK STATUS USER' "$hijau" ;;
        INFO) kotak 'RESPONS CEK USER' "$kuning" ;;
        FAIL) gagal 'Server menolak pengecekan status user.' ;;
        *) gagal 'Server merespons, tetapi kolom status tidak dikenali.' ;;
      esac
      printf 'Lingkungan    %s\nNIK           ****************\n' "$lingkungan"
      print -r -- "${hasil#*$'\n'}" ;;
    400|422) gagal 'Permintaan ditolak. Penyebab spesifik tidak dikenali dari respons server.' ;;
    403) gagal "Akses ditolak. Periksa izin akun untuk layanan $lingkungan." ;;
    404) gagal 'Endpoint atau data tidak ditemukan. Periksa environment dan permintaan.' ;;
    413) gagal 'Ukuran file melebihi batas layanan.' ;;
    415) gagal 'Format unggahan tidak didukung server.' ;;
    429) gagal 'Batas permintaan tercapai. Tunggu sebelum mencoba lagi.' ;;
    5??) gagal 'Terjadi gangguan pada layanan atau gateway. Periksa status transaksi sebelum mengulang.' ;;
    *) gagal 'Respons layanan tidak sesuai. Periksa status transaksi sebelum mencoba lagi.' ;;
  esac
}
# NIK dan passphrase hanya ada di subshell operasi. Kode 41 membatalkan sesi API di induk.
operasi() (
  local tty_awal='' kerja='' pertahankan=0 b_nik='' b_frasa='' jawaban=''
  local pdf='' folder='' target='' respons='' izin='' antarmuka='' pertanyaan='' kode='' rc
  local -a opsi
  trap bersihkan EXIT
  trap 'print; print "Operasi dihentikan. Jika proses signing sudah dikirim, cek hasil sebelum mengulang."; exit 130' INT TERM HUP
  if [[ $tindakan == sign ]]; then
    judul 'TANDA TANGANI PDF'
    print 'POST /api/sign/pdf'
    pertanyaan='Kirim dan tanda tangani sekarang?'
  else
    judul 'CEK STATUS USER'
    print 'GET /api/user/status/{nik}'
    pertanyaan='Lanjutkan pengecekan status user?'
  fi
  antarmuka=$(jalur)
  [[ -n $antarmuka ]] || gagal 'Rute ke server tidak ditemukan. Periksa VPN kantor.'
  printf 'Jalur jaringan   %s\n\n' "$antarmuka"
  if [[ $tindakan == sign ]]; then
    pilih_pdf
    kerja=$(mktemp -d "$folder/BSrE-XXXXXX") || gagal 'Folder asli tidak dapat ditulisi. Tidak ada dokumen yang dikirim.'
  else
    kerja=$(mktemp -d "${TMPDIR:-/tmp}/BSrE-XXXXXX") || gagal 'Folder sementara tidak dapat dibuat.'
  fi
  respons="$kerja/respons.json"
  input_pengguna
  printf '\n%s[%s]  %s%s\n' "$tebal" "$lingkungan" "$server" "$normal"
  [[ $tindakan == sign ]] && printf 'Dokumen   %s\n' "${(V)pdf:t}"
  IFS= read -r "izin?$pertanyaan [y/N]  " || batal
  [[ $izin == [yY] ]] || batal
  [[ "$(jalur)" == "$antarmuka" ]] || gagal 'Jalur jaringan berubah. Periksa kembali VPN.'
  opsi=(-q --silent --noproxy '*' --basic --connect-timeout 10 --max-time 90 --retry 0
        --output "$respons" --write-out '%{http_code}')
  if [[ $tindakan == sign ]]; then
    print 'Mengirim dokumen ke eSign Client…'
    kode=$(curl "${opsi[@]}" --config /dev/fd/3 3< <(konfigurasi) \
      -F 'file=@-;filename=dokumen.pdf;type=application/pdf' \
      -F 'tampilan=invisible' -F 'jenis_response=BASE64' \
      "http://$server/api/sign/pdf" < "$pdf")
    rc=$?
  else
    print 'Memeriksa status user…'
    kode=$(konfigurasi | curl "${opsi[@]}" --config - -H 'Accept: application/json')
    rc=$?
  fi
  if (( rc != 0 )); then
    if [[ $tindakan == sign ]]; then
      gagal "Transfer gagal (curl $rc). Periksa status signing sebelum mengulang."
    fi
    gagal "Koneksi cek user gagal (curl $rc). Periksa VPN dan server yang dipilih."
  fi
  print -r -- "HTTP $kode"
  if [[ $kode == 200 && $tindakan == sign ]]; then simpan_pdf; else periksa_respons; fi
)
trap 'pulihkan; hapus_sesi' EXIT
trap 'exit 130' HUP TERM
trap 'pulihkan; print' INT
while true; do
  case $layar in
    env)
      lingkungan=''; server=''; tindakan=''
      judul 'PILIH ENVIRONMENT'
      print '  [1]  Development   DEV    192.168.18.26'
      print '  [2]  Production    PROD   192.168.18.27'
      print '  [0]  Keluar'
      printf '\n%sServer memakai HTTP. Gunakan VPN atau jaringan kantor tepercaya.%s\n' "$kuning" "$normal"
      IFS= read -r 'pilihan?Pilih environment [1/2/0]  ' || break
      case $pilihan in
        1) lingkungan=DEV; server=192.168.18.26; layar=menu ;;
        2) lingkungan=PROD; server=192.168.18.27; layar=menu ;;
        0) break ;;
        *) print 'Pilih 1, 2, atau 0.' ;;
      esac
      if [[ -n $server && $sesi_server != "$server" ]]; then hapus_sesi; fi ;;
    menu)
      judul 'MENU UTAMA'
      print '  [1]  Tanda tangani PDF'
      print '  [2]  Cek status user'
      print '  [3]  Ganti environment'
      if [[ -n $sesi_server ]]; then print '  [4]  Ganti akun API'; fi
      print '  [0]  Keluar'
      if [[ $lingkungan == DEV ]]; then
        printf '\n%sKhusus DEV. Gunakan akun API dan identitas uji DEV.%s\n' "$kuning" "$normal"
      else
        print; print 'Gunakan akun API dan identitas pengguna PROD.'
      fi
      if [[ -n $sesi_server ]]; then
        IFS= read -r 'pilihan?Pilih menu [1/2/3/4/0]  ' || break
      else
        IFS= read -r 'pilihan?Pilih menu [1/2/3/0]  ' || break
      fi
      case $pilihan in
        1) tindakan=sign; layar=aksi ;;
        2) tindakan=user; layar=aksi ;;
        4) hapus_sesi; print 'Akun API akan diminta saat operasi berikutnya.' ;;
        3) layar=env ;;
        0) break ;;
        *) print 'Pilihan tidak tersedia.' ;;
      esac ;;
    aksi)
      if siapkan_sesi; then
        operasi
        hasil_operasi=$?
        if (( hasil_operasi == 41 )); then
          hapus_sesi
          print 'Masukkan kembali akun API pada operasi berikutnya.'
        fi
      else
        pulihkan
        hapus_sesi
        print 'Input akun dibatalkan. Tidak ada permintaan yang dikirim.'
      fi
      layar=lanjut ;;
    lanjut)
      print
      printf '%sTINDAKAN SELANJUTNYA   [%s]%s\n' "$tebal" "$lingkungan" "$normal"
      if [[ $tindakan == sign ]]; then print '  [1]  Tanda tangani PDF lain'; else print '  [1]  Cek user lain'; fi
      print '  [2]  Menu utama'
      print '  [3]  Ganti environment'
      print '  [0]  Keluar'
      IFS= read -r 'pilihan?Pilih tindakan [1/2/3/0]  ' || break
      case $pilihan in
        1) layar=aksi ;;
        2) layar=menu ;;
        3) layar=env ;;
        0) break ;;
        *) print 'Pilihan tidak tersedia.' ;;
      esac ;;
  esac
done
print 'Sesi selesai.'
