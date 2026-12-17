import csv,sqlite3,pathlib
base=pathlib.Path(__file__).parent
db=sqlite3.connect(base/'English-11.tmp')
db.execute("PRAGMA journal_mode=OFF")
db.execute("CREATE TABLE IF NOT EXISTS words(term text primary key, ipa text, zh text, forms text, tags text, en text) WITHOUT ROWID")
def entries():
    with open(base/'ecdict.csv',encoding='utf-8-sig',newline='') as f:
        for row in csv.DictReader(f):
            key=row['word'].strip().lower()
            if key and row['translation']:
                yield key,row['phonetic'],row['translation'].replace('\\n','\n'),row['exchange'],row['tag'],'\n'.join(row['definition'].replace('\\n','\n').splitlines()[:3])
db.executemany("INSERT OR IGNORE INTO words VALUES(?,?,?,?,?,?)",entries())
n=db.execute('select count(*) from words').fetchone()[0]
print(n,'entries')
if n<100000: raise ValueError('Incomplete dictionary')
db.commit()
db.close()
(base/'English-11.tmp').replace(base/'English.sqlite')

