#!/usr/bin/env bash
# Object Lock (WORM) doğrulama testi. Kanıt hattı (evidence) için ZORUNLU bir önkoşuldur.
# Kullanım: S3_ENDPOINT=http://127.0.0.1:8333 S3_ACCESS_KEY=... S3_SECRET_KEY=... bash test-object-lock.sh
# Gerekli: docker (amazon/aws-cli imajı çekilir)
set -uo pipefail
: "${S3_ENDPOINT:?S3_ENDPOINT verin}" "${S3_ACCESS_KEY:?}" "${S3_SECRET_KEY:?}"
B="ftsiem-locktest-$(date +%s)"
aws() {
  docker run --rm --network host -e AWS_ACCESS_KEY_ID="$S3_ACCESS_KEY" -e AWS_SECRET_ACCESS_KEY="$S3_SECRET_KEY" \
    -e AWS_DEFAULT_REGION=us-east-1 -v /tmp:/tmp amazon/aws-cli --endpoint-url "$S3_ENDPOINT" "$@"
}
pass=0; fail=0
ok()  { echo "  GEÇTİ: $*"; pass=$((pass+1)); }
bad() { echo "  KALDI: $*"; fail=$((fail+1)); }

echo "1) Object Lock etkin bucket"
aws s3api create-bucket --bucket "$B" --object-lock-enabled-for-bucket >/dev/null 2>&1 && ok "bucket oluştu" || { bad "Object Lock'lu bucket oluşturulamadı"; echo "Sonuç: bu depolama Object Lock'u DESTEKLEMİYOR olabilir."; exit 1; }

echo "2) Kayıt yaz ve 1 dakikalık COMPLIANCE retention ver"
echo "test $(date -u +%FT%TZ)" > /tmp/ftsiem-lock.txt
VID=$(aws s3api put-object --bucket "$B" --key a.txt --body /tmp/ftsiem-lock.txt \
  --object-lock-mode COMPLIANCE --object-lock-retain-until-date "$(date -u -d '+1 minute' +%FT%TZ)" \
  --query VersionId --output text 2>/dev/null)
[[ -n "$VID" && "$VID" != "None" ]] && ok "retention'lı nesne yazıldı (versiyon: $VID)" || bad "retention ile yazılamadı"

echo "3) Süre dolmadan silme reddedilmeli"
if aws s3api delete-object --bucket "$B" --key a.txt --version-id "$VID" >/dev/null 2>&1; then
  bad "retention süresi dolmadan SİLİNEBİLDİ (WORM çalışmıyor)"
else
  ok "silme reddedildi"
fi

echo "4) Üzerine yazma yeni versiyon üretmeli, eskisi korunmalı"
aws s3api put-object --bucket "$B" --key a.txt --body /tmp/ftsiem-lock.txt >/dev/null 2>&1
aws s3api get-object --bucket "$B" --key a.txt --version-id "$VID" /tmp/ftsiem-lock.out >/dev/null 2>&1 \
  && ok "eski versiyon hâlâ okunabiliyor" || bad "eski versiyon kayboldu"

echo
echo "Sonuç: $pass geçti, $fail kaldı."
echo "Not: retention bitince (1 dk) bucket içeriğini silerek temizleyebilirsiniz: bucket=$B"
[[ $fail -eq 0 ]]
