import re
from lxml import etree


def refine(filename: str):
    with open(filename, 'rb') as f:
        content = f.read()

    tree = etree.fromstring(content, etree.HTMLParser())
    return (div.xpath('.//text()') for div in tree.xpath('//*[@id="fieldset1"]/div') if len(div.xpath('.//text()')) == 5)


def iter():
    name = 'day{0} 词汇题专项练习.html'

    for n in range(1, 13):
        for i in refine(name.format(n)):
            yield re.sub(r'^(\d+?)、', '', i[0]), [re.sub(r'^[A-D]、', '', j) for j in i[1:]]


def main():

    p1 = 'CBAAC, DACBD CBBCB, DBADD BCACB, BAADC DCCBC,DCDAB AADBA, BCBCD AABCB, CACAC CDCAD, DBCAD CBCBD,BCBCC CADCA, DBBDA BACAD,BDACA BDBAB, BCDAA CBBCB, ABCCD CABCB,DBBCC ABDAA, DDBCB CBDAC,ABCBD ABDBB,CABDB ABADC,DCDBD CDABD, AADCC ADBAC, BBDBC BABBD, CBAAC ADCDC, BCADB ACADB, CCDBA CAAAB, CBDCC CADCC, ACCAD BCCBA, DBCAC DBBDD, BACBC AADCA, BBCDB ABDAD, BAABC DBBCD,DBCCB AADBC, BADCC BCDCD, CADBC CBCBB,DCDDA CADCC, BDADA AADAA, CDABA BCCCD,DABCC BACBD;CBBCA CADAB, ACBDA ABBDD, BDACB ADBAA, BBCBB'.replace(
        ',', ' ').replace(';', ' ')
    p2 = 'BBCCB, ADBAB ACCAD, BABCD CBBCB, AABAD CABCA, DAADA BCDDC, BBADD CBCAB,ADCCB ABACC, CAADC DBDBA, BABAC DBCAA, CBACC BBDCA, CADBA BBAAA,ACDCB ACBAD, AADCD BBAAC, DBBCD BADBC, BACCB DADAB, BCBBB BDCAA, BDBBD CBAAB, CBACC BDAAC, DCBBA BCADB, BDCBC AABDC, AACCC BCCAD, ADABC CADAC, BDBDA BACBD, DBDAA BCDB'.replace(
        ',', ' ').replace(';', ' ')

    ans = p1.split() + p2.split()
    assert len(ans) == 624//5+1

    with open('vocabulary.md', 'w') as f:

        f.write('## TPO1-54 词汇题专项练习\n\n')

        count = 1
        for q, c in iter():
            f.write(f'**{count}、{q}**\n')
            f.write(f'\n')
            # f.write(f'    - {c[0]}\n')
            # f.write(f'    - {c[1]}\n')
            # f.write(f'    - {c[2]}\n')
            # f.write(f'    - {c[3]}\n')
            f.write(f'- a) {c[0]}\n')
            f.write(f'- b) {c[1]}\n')
            f.write(f'- c) {c[2]}\n')
            f.write(f'- d) {c[3]}\n')
            f.write(f'\n')

            count += 1

        f.write('## TPO1-54 词汇题专项练习答案\n\n')
        f.write(f'|    题号   |    答案    |\n')
        f.write(f'| ------- | ----------- |\n')

        count = 1
        for x in (','.join(ans[i*2:i*2+2] if len(ans[i*2:]) > 2 else [ans[i*2]]) for i in range(len(ans)//2+1)):
            l = len(x.replace(',', ''))
            f.write(f'| {count}-{count+l-1} | {x} |\n')
            count += l


if __name__ == '__main__':
    main()
