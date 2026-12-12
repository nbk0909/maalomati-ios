"""Reference implementation of the program's encryption (same algorithm as app/crypto.py) used to check
that the iPhone app reads and writes exactly the same values. Test data only: no real data or keys."""
import base64, hashlib, hmac, json, os, struct, sys

def derive(p, salt, it): return hashlib.pbkdf2_hmac("sha256", p.encode(), salt, it, dklen=64)
def xor(k, nonce, data):
    s = b"".join(hmac.new(k, nonce + struct.pack(">I", n), hashlib.sha256).digest() for n in range((len(data) + 31) // 32))
    return bytes(a ^ b for a, b in zip(data, s))
def seal(raw, key, v):
    nonce = os.urandom(16); body = xor(key[:32], nonce, raw)
    return nonce + body + hmac.new(key[32:], v + nonce + body, hashlib.sha256).digest()[:16]
def open_(blob, key, v):
    nonce, body, tag = blob[:16], blob[16:-16], blob[-16:]
    assert hmac.compare_digest(tag, hmac.new(key[32:], v + nonce + body, hashlib.sha256).digest()[:16]), "tag"
    return xor(key[:32], nonce, body)
def enc_text(t, key): return "enc1:" + base64.urlsafe_b64encode(seal(t.encode(), key, b"enc1")).decode().rstrip("=")
def dec_text(v, key):
    d = v[5:]; return open_(base64.urlsafe_b64decode(d + "=" * (-len(d) % 4)), key, b"enc1").decode()
def hash_pw(p):
    salt = os.urandom(16); return base64.b64encode(salt).decode() + "$" + base64.b64encode(hashlib.pbkdf2_hmac("sha256", p.encode(), salt, 120000)).decode()
def check_pw(p, h):
    s, d = h.split("$", 1); return hmac.compare_digest(hashlib.pbkdf2_hmac("sha256", p.encode(), base64.b64decode(s), 120000), base64.b64decode(d))

TEXTS = ["", "a", "محمد عبدالله الكويتي", "289010112345", "2031-05-17", "x" * 31, "y" * 32, "قطعة 4، شارع 12، جادة 3 - شقة" * 5]

if sys.argv[1] == "make":
    phrase = "كلمة-تشفير تجريبية 123"
    salt = os.urandom(16); key = derive(phrase, salt, 300000)
    settings = json.dumps({"salt": base64.b64encode(salt).decode(), "iterations": 300000, "verifier": enc_text("civil-registry-key-ok", key)})
    blob = os.urandom(1000)
    print(json.dumps({"passphrase": phrase, "settings": settings, "key_hex": key.hex(),
                      "texts": [[t, enc_text(t, key)] for t in TEXTS],
                      "bytes_plain": base64.b64encode(blob).decode(),
                      "bytes_enc": base64.b64encode(b"ENC1" + seal(blob, key, b"ENC1")).decode(),
                      "password": "Pass-كلمة-1", "password_hash": hash_pw("Pass-كلمة-1")}, ensure_ascii=False))
else:
    vec = json.load(open(sys.argv[2])); out = json.load(open(sys.argv[3])); key = bytes.fromhex(vec["key_hex"])
    for plain, enc in out["texts"]:
        assert dec_text(enc, key) == plain, ("text", plain)
    raw = base64.b64decode(out["bytes_enc"]); assert raw[:4] == b"ENC1"
    assert open_(raw[4:], key, b"ENC1") == base64.b64decode(vec["bytes_plain"]), "bytes"
    assert check_pw(vec["password"], out["password_hash"]), "password hash"
    assert not check_pw("wrong", out["password_hash"])
    print("Python reads everything the iPhone code wrote: OK")
