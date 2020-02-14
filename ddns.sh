#/bin/sh

# Check Dependences
which curl > /dev/null || (echo "no curl installed" && exit 1)
which jq   > /dev/null || (echo "no jq installed" && exit 1)

TAG="update-ddns"
DEBUG=0

EMAIL="example@mail.com"
TOKEN="e4808ed2d91e85c0393e737fa7649cd429f41"
ZONE_NAME="example.com"
RECORD_NAME="sub.example.com"
TTL="120"

# echo && logger
logging() {
    [ $DEBUG -ne 0 ] && echo $@ && logger -t $TAG $@
}

CURL="curl -s -m 5"
IP=$($CURL -4 ip.sb || $CURL api.ipify.org || $CURL ip-api.com/line/\?fields\=query)
[ "$IP" != "" ] && logging "CURRENT_IP=$IP" || (logging "QUERY IP FAILED" && exit 1)

CURL="curl -s \
  -H Content-Type:application/json \
  -H X-Auth-Email:$EMAIL \
  -H X-Auth-Key:$TOKEN"

ZONE_ID=$($CURL "https://api.cloudflare.com/client/v4/zones?name=$ZONE_NAME" | jq -r '{"result"}[] | .[0] | .id')
logging "ZONE_ID=$ZONE_ID"

RECORD_ID=$($CURL "https://api.cloudflare.com/client/v4/zones/$ZONE_ID/dns_records?name=$RECORD_NAME" | jq -r '{"result"}[] | .[0] | .id')
logging "RECORD_ID=$RECORD_ID"

RECORD_IP=$($CURL "https://api.cloudflare.com/client/v4/zones/$ZONE_ID/dns_records/$RECORD_ID" | jq -r '{"result"}[] | .content')
logging "RECORD_IP=$RECORD_IP"

if [ "$RECORD_IP" == "$IP" ]; then
    logging "RECORD_IP equal CURRENT_IP" && exit 0
else
    logging "RECORD_IP != CURRENT_IP"
fi

# UPDATE DNS RECORD
STATUS=$($CURL -X PUT "https://api.cloudflare.com/client/v4/zones/$ZONE_ID/dns_records/$RECORD_ID" \
--data "{\"type\":\"A\",\"name\":\"$RECORD_NAME\",\"content\":\"$IP\",\"ttl\":$TTL,\"proxied\":false}" | jq .success)

if [ "$STATUS" == "true" ];then
    logging "DNS RECORD UPDATED SUCCESSFULLY"
else
    logging "DNS RECORD UPDATED FAILED: $STATUS"
fi

exit 0