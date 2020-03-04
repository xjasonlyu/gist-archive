#!/bin/sh

DEBUG=0

EMAIL="example@mail.com"
API_KEY="e4808ed2d91e85c0393e737fa7649cd429f41"
ZONE_NAME="example.com"
RECORD_NAME="sub.example.com"

_curl() {
    curl -fs -m5 \
    -H Content-Type:application/json \
    -H X-Auth-Email:"$EMAIL" \
    -H X-Auth-Key:"$API_KEY" "$@"
}

_getip() {
    curl -fs -m5 --noproxy "*" "$@"
}

_log() {
    [ $DEBUG -ne 0 ] && echo $@
}

ZONE_ID=$(_curl "https://api.cloudflare.com/client/v4/zones?name=$ZONE_NAME" | jq -r '{"result"}[] | .[0] | .id')
_log "ZONE_ID=$ZONE_ID"

RECORD_ID=$(_curl "https://api.cloudflare.com/client/v4/zones/$ZONE_ID/dns_records?name=$RECORD_NAME" | jq -r '{"result"}[] | .[0] | .id')
_log "RECORD_ID=$RECORD_ID"

IP=$(_getip ip.sb || _getip api.ipify.org || echo "$1")
_log "CURRENT_IP=$IP"

_curl -o /dev/null -X PUT "https://api.cloudflare.com/client/v4/zones/$ZONE_ID/dns_records/$RECORD_ID" \
--data "{\"type\":\"A\",\"name\":\"$RECORD_NAME\",\"content\":\"$IP\",\"ttl\":120,\"proxied\":false}"

if [ $? -eq 0 ];then
    _log "RECORD: $RECORD_NAME => $IP"
    /sbin/ddns_custom_updated 1 && exit 0
else
    _log "RECORD UPDATE FAILED"
    /sbin/ddns_custom_updated 0 && exit 1
fi
