"""Look-alike web addresses: micrisoft.com, paypa1-secure.com, sbi.co.in.verify-login.top.

Scammers register a domain that reads like a real brand at a glance. This
finds them with no network and no AI, so the same answer comes back when the
server's AI is down and when the phone is offline. The phone has the same
logic in lib/services/lookalike_domains.dart; test_lookalike.py and
test/lookalike_domains_test.dart hold the same cases so the two stay equal.
"""

import re
from typing import Dict, List, Optional, Set, Tuple

# token -> (name shown to people, the domains that really belong to it)
BRANDS: Dict[str, Tuple[str, Set[str]]] = {
    "microsoft": ("Microsoft", {"microsoft.com", "live.com", "office.com", "outlook.com",
                                "microsoftonline.com", "windows.com", "msn.com", "bing.com", "xbox.com", "skype.com"}),
    "google": ("Google", {"google.com", "google.co.in", "gmail.com", "youtube.com", "goo.gl", "g.co",
                          "gstatic.com", "googleusercontent.com", "android.com", "withgoogle.com", "googleapis.com"}),
    "apple": ("Apple", {"apple.com", "icloud.com", "me.com"}),
    "amazon": ("Amazon", {"amazon.com", "amazon.in", "amazon.co.uk", "amazonaws.com", "amzn.in", "amzn.to", "a.co"}),
    "flipkart": ("Flipkart", {"flipkart.com", "fkrt.it", "myntra.com"}),
    "paypal": ("PayPal", {"paypal.com", "paypal.me"}),
    "paytm": ("Paytm", {"paytm.com", "paytmbank.com", "paytm.in", "paytm.me"}),
    "phonepe": ("PhonePe", {"phonepe.com", "phon.pe"}),
    "sbi": ("State Bank of India", {"sbi.co.in", "onlinesbi.sbi", "onlinesbi.com", "sbicard.com", "sbilife.co.in",
                                    "sbi.bank.in", "yonosbi.com", "sbiyono.sbi", "sbi.sbi"}),
    "hdfc": ("HDFC Bank", {"hdfcbank.com", "hdfc.com", "hdfcbank.net", "hdfclife.com", "hdfcergo.com"}),
    "hdfcbank": ("HDFC Bank", {"hdfcbank.com", "hdfc.com", "hdfcbank.net", "hdfclife.com", "hdfcergo.com"}),
    "icici": ("ICICI Bank", {"icicibank.com", "icicilombard.com", "iciciprulife.com", "icici.com"}),
    "icicibank": ("ICICI Bank", {"icicibank.com", "icicilombard.com", "iciciprulife.com", "icici.com"}),
    "axisbank": ("Axis Bank", {"axisbank.com", "axis.bank.in"}),
    "kotak": ("Kotak Mahindra Bank", {"kotak.com", "kotak.bank.in", "kotk.in"}),
    "pnb": ("Punjab National Bank", {"pnbindia.in", "netpnb.com", "pnb.bank.in"}),
    "irctc": ("IRCTC", {"irctc.co.in", "irctc.com"}),
    "uidai": ("UIDAI (Aadhaar)", {"uidai.gov.in"}),
    "npci": ("NPCI", {"npci.org.in"}),
    "netflix": ("Netflix", {"netflix.com", "nflx.com"}),
    "facebook": ("Facebook", {"facebook.com", "fb.com", "fb.me", "messenger.com"}),
    "instagram": ("Instagram", {"instagram.com", "instagr.am"}),
    "whatsapp": ("WhatsApp", {"whatsapp.com", "whatsapp.net", "wa.me"}),
    "linkedin": ("LinkedIn", {"linkedin.com", "lnkd.in"}),
    "twitter": ("X (Twitter)", {"twitter.com", "x.com", "t.co"}),
    "telegram": ("Telegram", {"telegram.org", "t.me", "telegram.me"}),
    "jio": ("Jio", {"jio.com", "jiocinema.com", "ril.com"}),
    "airtel": ("Airtel", {"airtel.in", "airtel.com"}),
    "dhl": ("DHL", {"dhl.com", "dhl.co.in"}),
    "fedex": ("FedEx", {"fedex.com"}),
    "bluedart": ("Blue Dart", {"bluedart.com"}),
    "indiapost": ("India Post", {"indiapost.gov.in"}),
    "swiggy": ("Swiggy", {"swiggy.com", "swiggy.in"}),
    "zomato": ("Zomato", {"zomato.com"}),
    "truecaller": ("Truecaller", {"truecaller.com"}),
    "binance": ("Binance", {"binance.com"}),
    "coinbase": ("Coinbase", {"coinbase.com"}),
}

# Words scammers bolt onto a brand name to look official.
BOLT_ONS = {
    "secure", "security", "login", "signin", "verify", "verification", "kyc", "update", "support", "care",
    "customercare", "help", "helpdesk", "bank", "banking", "netbanking", "pay", "payment", "payments",
    "refund", "offer", "offers", "reward", "rewards", "account", "alert", "online", "official", "service",
    "services", "otp", "claim", "wallet", "app", "india", "id", "mail", "billing", "recovery",
}

TLDS = (
    "com|net|org|in|co|io|top|xyz|info|biz|online|site|live|app|club|shop|store|link|click|support|help|vip|icu|"
    "cc|me|us|uk|ru|cn|tk|ml|ga|cf|gq|pw|ws|buzz|fun|work|cyou|rest|sbs|today|world|life|page|cloud|digital|"
    "email|services|ltd|bank|gov|edu|ac|nic|dev|sbi|pe"
)
HOST_RE = re.compile(
    r"(?<![a-z0-9.-])((?:[a-z0-9](?:[a-z0-9-]*[a-z0-9])?\.)+(?:" + TLDS + r"))(?![a-z0-9-])",
    re.IGNORECASE,
)

_SECOND_LEVEL = {"co", "com", "org", "net", "gov", "ac", "nic", "edu", "bank"}
_LEET = str.maketrans({"0": "o", "1": "l", "3": "e", "4": "a", "5": "s", "$": "s"})


def registrable(host: str) -> str:
    labels = host.lower().strip(".").split(".")
    if len(labels) >= 3 and len(labels[-1]) == 2 and labels[-2] in _SECOND_LEVEL:
        return ".".join(labels[-3:])
    return ".".join(labels[-2:])


def _normalize(s: str) -> str:
    return s.lower().translate(_LEET).replace("rn", "m").replace("vv", "w")


def _distance(a: str, b: str) -> int:
    prev = list(range(len(b) + 1))
    for i, ca in enumerate(a, 1):
        cur = [i]
        for j, cb in enumerate(b, 1):
            cur.append(min(prev[j] + 1, cur[j - 1] + 1, prev[j - 1] + (ca != cb)))
        prev = cur
    return prev[-1]


def _is_official(rd: str) -> bool:
    if rd.endswith((".gov.in", ".nic.in", ".ac.in", ".edu.in")):
        return True
    return any(rd in domains for _, domains in BRANDS.values())


def check_host(host: str) -> Optional[dict]:
    """None if the host is fine, else {brand, name, kind, host, official}."""
    host = host.lower().strip(".")
    rd = registrable(host)
    if _is_official(rd):
        return None
    sld = rd.split(".")[0]
    sub_labels = host[: -len(rd)].strip(".").split(".") if host != rd else []

    def hit(token: str, kind: str) -> dict:
        name, official = BRANDS[token]
        return {"brand": token, "name": name, "kind": kind, "host": host,
                "official": sorted(official)[0]}

    sld_tokens = [t for t in re.split(r"[-_]", sld) if t]
    sld_norm = [_normalize(t) for t in sld_tokens]

    for token in BRANDS:
        # A look-alike spelling: it reads as the brand but is not spelled as it.
        for raw, norm in zip(sld_tokens, sld_norm):
            if raw != token and norm == token:
                return hit(token, "lookalike")
            if len(token) >= 5 and raw != token and abs(len(raw) - len(token)) <= 2:
                limit = 1 if len(token) <= 7 else 2
                if 0 < _distance(norm, token) <= limit:
                    return hit(token, "lookalike")
    for token in BRANDS:
        # The brand's own name, on a site that is not theirs.
        if token in sld_tokens:
            return hit(token, "brand_name")
        joined = _normalize(sld.replace("-", ""))
        for bolt in BOLT_ONS:
            if joined in (token + bolt, bolt + token):
                return hit(token, "brand_name")
        if any(token == _normalize(lbl) for lbl in sub_labels):
            return hit(token, "subdomain")
    return None


def find_hosts(text: str) -> List[str]:
    seen: List[str] = []
    for m in HOST_RE.finditer(text):
        h = m.group(1).lower()
        if h not in seen:
            seen.append(h)
    return seen


def find_lookalikes(text: str) -> List[dict]:
    out = []
    for h in find_hosts(text):
        r = check_host(h)
        if r:
            out.append(r)
    return out


def describe(hit: dict) -> Tuple[str, str, int]:
    """(label, plain-words description, points) for a finding."""
    real = hit["official"]
    if hit["kind"] == "lookalike":
        return ("Look-alike web address",
                f"{hit['host']} is spelled to look like {hit['name']} ({real}), but it is not their site. "
                "Scammers copy a trusted name with one letter changed.", 70)
    if hit["kind"] == "subdomain":
        return ("Fake web address",
                f"{hit['host']} starts with {hit['name']}'s name, but the real site is the end of the address, "
                "and that is not theirs.", 65)
    return ("Not the real site",
            f"{hit['host']} uses the name {hit['name']} but is not their site ({real}).", 60)
