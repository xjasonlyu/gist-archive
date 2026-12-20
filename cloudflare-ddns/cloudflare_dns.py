#!/usr/bin/env python

import sys
import json
import requests


# Simple Cloudflare API
class Couldflare(object):

    def __init__(self, email, apiKey):
        self.email = email
        self.apiKey = apiKey

    def _request(self, method='GET', url='', **kwargs):
        h = {
            'Content-Type': 'application/json',
            'X-Auth-Email': self.email,
            'X-Auth-Key': self.apiKey
            }
        # default timeout: 5s
        s = requests.Session()
        s.trust_env = False
        r = s.request(method, url, headers=h, timeout=5, **kwargs)
        return r.json()

    def getZoneID(self, zoneName):
        return self._request(
            url='https://api.cloudflare.com/client/v4/zones?name=%s' % zoneName
            )['result'][0]['id']

    def getRecord(self, zoneID, recordName):
        return self._request(
            url='https://api.cloudflare.com/client/v4/zones/%s/dns_records?name=%s' % (zoneID, recordName)
            )

    def postRecord(self, zoneID, recordData):
        return self._request(
            method='POST',
            url='https://api.cloudflare.com/client/v4/zones/%s/dns_records' % zoneID,
            data=json.dumps(recordData)
            )

    def putRecode(self, zoneID, recordID, recordData):
        return self._request(
            method='PUT',
            url='https://api.cloudflare.com/client/v4/zones/%s/dns_records/%s' % (zoneID, recordID),
            data=json.dumps(recordData)
            )

    def updateRecordIP(self, recordName, ip):
        zoneName = '.'.join(recordName.split('.')[-2:])
        zoneID = self.getZoneID(zoneName)
        # Record Data
        recordData = {'type': 'A', 'name': recordName, 'content': ip, 'ttl': 120, 'proxied': False}
        # Records
        record = self.getRecord(zoneID, recordName)
        if not record['result']:
            # create record
            return self.postRecord(zoneID, recordData)

        firstResult = record['result'][0]
        if firstResult['content'] == ip:
            return record
        # update record
        recordID = record[0]['id']
        return self.putRecode(zoneID, recordID, recordData)


def getIP():
    def curl(url):
        s = requests.Session()
        s.trust_env = False
        r = s.get(
            url, timeout=5,
            headers={'User-Agent': 'curl', 'Accept': '*/*'}
            )
        r.raise_for_status()
        return r.text

    providers = (
        'http://ip.sb',
        'http://api.ipify.org',
        'http://ifconfig.io/ip'
        )
    for provider in providers:
        try:
            ip = curl(provider)
        except:
            continue
        else:
            return ip.strip()


def main():
    # params
    if len(sys.argv) == 4:
        ip = getIP()
        email, apiKey, recordName = sys.argv[1:]
    elif len(sys.argv) == 5:
        email, apiKey, recordName, ip = sys.argv[1:]
    else:
        sys.exit('Usage: python %s username password hostname [ip]' % __file__)

    cf = Couldflare(email, apiKey)
    try:
        result = cf.updateRecordIP(recordName, ip)
    except Exception as e:
        result = {'success': False, 'messages': e}

    if not result['success']:
        print('Record: update failed: %s' % result['messages'])
    else:
        print('Record: %s => %s updated!' % (recordName, ip))


if __name__ == '__main__':
    main()
