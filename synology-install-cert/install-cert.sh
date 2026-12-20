#!bin/sh

ACME_DIR="/volume1/docker/acme.sh/default"
SYNO_DIR="/usr/syno/etc/certificate/system/default"

# User check
if [ $UID -ne 0 ]
then
    echo "Run as root!" && exit 1
fi

# Files Check
if ! { [ -f "$ACME_DIR/cert.pem" ] \
    && [ -f "$ACME_DIR/privkey.pem" ] \
    && [ -f "$ACME_DIR/fullchain.pem" ]; };
then
    echo "Certificate files are missing" && exit 1
fi

# Difference check
if diff --brief "$ACME_DIR/cert.pem" "$SYNO_DIR/cert.pem" &> /dev/null \
    && diff --brief "$ACME_DIR/privkey.pem" "$SYNO_DIR/privkey.pem" &> /dev/null \
    && diff --brief "$ACME_DIR/fullchain.pem" "$SYNO_DIR/fullchain.pem" &> /dev/null
then
    echo "Certificate files are same!" && exit 0
else
    echo "Certificate files aren't same!"
fi

# Copy certificate files
cp -f "$ACME_DIR/cert.pem" "$SYNO_DIR/cert.pem" && chmod 400 "$SYNO_DIR/cert.pem" \
    && cp -f "$ACME_DIR/privkey.pem" "$SYNO_DIR/privkey.pem" && chmod 400 "$SYNO_DIR/privkey.pem" \
    && cp -f "$ACME_DIR/fullchain.pem" "$SYNO_DIR/fullchain.pem" && chmod 400 "$SYNO_DIR/fullchain.pem"

# Reload
if [ $? -ne 0 ]
then
    echo "Certificate installation failed!" && exit 1
else
    echo "Certificate installation succeed!" && /usr/syno/sbin/synoservicectl --reload nginx
fi
