<pre>
<code>
cat /var/version && echo ""
set -eux

if [[ -f "certs/certificate.pem" && -f "certs/privatekey.pem" ]]; then
  om --env env/"${ENV_FILE}" create-certificate-authority \
   --format json \
   --certificate-pem "$(&lt;certs/certificate.pem)" \
   --private-key-pem "$(&lt;certs/privatekey.pem)"
else
  om --env env/"${ENV_FILE}" generate-certificate-authority
fi

</code>
</pre>
