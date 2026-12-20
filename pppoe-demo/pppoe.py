from scapy.all import *
from struct import *
import threading


def packet(code=0x09, len=12, macadd='ff:ff:ff:ff:ff:ff'):
    a = Ether()/PPPoE()/Raw()
    a.dst = macadd
    a.type = 0x8863
    a.payload.version = 1
    a.payload.type = 1
    a.payload.code = code
    a.payload.len = len
    a.payload.payload.load = pack(
        "12B", 0x01, 0x01, 0, 0, 0x01, 0x03, 0, 0x04, 0x25, 0x1d, 0, 0)
    return a


def sniffPPPoE():
    c = sniff(filter='pppoed', count=2)
    for i in c:
        i.show()


t = threading.Thread(target=sniffPPPoE)

if __name__ == '__main__':
    t.start()
    time.sleep(1)
    sendp(packet(code=0x09))
