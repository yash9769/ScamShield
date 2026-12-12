"""Source of truth for the multilingual scam rules shared by the server (Python) and the phone (Dart).

Run:  python3 tool/gen_lexicon.py
Writes server/scam_lexicon.json and lib/services/scam_lexicon.dart.

A concept is a list of stems. A stem matches a lower-cased message as:
  - 're:<regex>'        raw regex
  - ASCII text          word-start match ('kyc' matches 'kyc,' and 'kycs'); end with '$' for a whole word
  - non-ASCII text      plain substring (Devanagari has no reliable word boundaries)
A rule fires when every concept in `all` is present, at least one in `any` (if given),
and none of `none`.  `needs_link` rules also need a web address in the message.
"""
import json, os
root = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))

C = {}
def concept(name, *stems): C[name] = list(stems)

concept("AMOUNT", r"re:\b\d{1,3}(,\d{2,3})+\b", r"re:\d{3,6}\s*(daily|per day|a day|roz|रोज़|रोज|दररोज|हर दिन|प्रति दिन|per hour|हर घंटे|तासाला|प्रति तास)", r"re:(rs\.?|₹|inr)\s?\d", r"re:\d[\d,]*\s?(rs\b|rupees?|rupay\w*|₹|/-)", "रुपय", "रुपये", "रुपयां", "रू.", "रु.", r"re:\d\s*(lakh|lac|crore|लाख|लाखां|करोड)")
concept("LINK", r"re:https?://", r"re:www\.", r"re:[a-z0-9][a-z0-9-]*\.(com|in|net|org|co|xyz|top|cc|live|online|info|link|click|icu|vip|site|club|buzz|pw|shop|app|apk|cfd|sbs|me|ly)(/|\b)", "bit.ly", "tinyurl", "click$", "क्लिक", "this link", "इस लिंक", "is link", "link par", "link se", "link below", "attached link", "following link", "लिंक पर", "लिंक से", "लिंकवर", "या लिंक", "ya link", "link:", "लिंक:")
concept("CALLTO", "call$", "कॉल", "whatsapp", "व्हाट्सएप", "व्हाट्सऐप", "व्हॉट्सॲप", "व्हाट्स", "telegram", "टेलीग्राम", "टेलिग्राम", "संपर्क", "contact$", "press 9", "9 दब", "9 दाब", r"re:\b[6-9]\d{9}\b", r"re:\b[6-9][\dx]{0,2}x{4,}\d*", r"re:\+\d{1,3}[\s-]?\d")
concept("URGENT", "immediately", "urgent", "right now", "turant", "तुरंत", "तत्काळ", "त्वरित", "फौरन", "abhi$", "अभी", "आत्ताच", "आत्ता ", "aaj raat", "आज रात", "tonight", "आज रात्री", "aaj hi", "आज ही", "आजच", "last chance", "आखिरी", "आखरी", "शेवटची", "last warning", "final notice", "final reminder", "अंतिम", r"re:within\s+\d+\s*(hours?|hrs?|minutes?|mins?)", r"re:\d+\s*(घंटे|घंटों|ghante|ghanta|तास|तासांत|तासात|hours?|hrs?)", r"re:\b\d+\s*(मिनट|मिनिट)", "24 घंटे", "24 तास")
concept("KYC", "kyc", "केवायसी", "केवाईसी", "pan update", "update$", "अपडेट", "verify", "verification", "सत्यापित", "सत्यापन", "पडताळ", "बायोमेट्रिक", "biometric", "renew", "नवीनीकरण", "नूतनीकरण", "reactivat", "फिर से चालू", "पुन्हा सुरू", "dobara chalu", "unblock", "खोलने", "उघडण्यासाठी", "kholne")
concept("ACCOUNT", "account", "a/c", "खाता", "खाते", "खात्य", "netbanking", "net banking", "sim$", "सिम", "card$", "कार्ड", "कनेक्शन", "connection", "pan$", "पैन", "पॅन", "aadhaar", "aadhar", "आधार", "voter", "वोटर", "मतदार", "licence", "license", "apple id", "एप्पल", "ॲपल", "icloud", "gmail", "google account", "facebook", "फेसबुक", "fastag", "फास्टैग", "फास्टॅग", "फास्टेग", "wallet", "वॉलेट", "paytm", "पेटीएम", "upi$", "यूपीआई", "यूपीआय", "bank", "बैंक", "बँक", "gas$", "गैस", "गॅस", "ayushman", "आयुष्मान", "instagram", "इंस्टाग्राम", "इन्स्टाग्राम", "netflix", "नेटफ्लिक्स", "electricity", "बिजली", "बीजली", "वीज", "bijli", "policy", "पॉलिसी", "mobile number", "मोबाइल नंबर", "मोबाईल नंबर", "aapka number", "your number", "number will", "आपका नंबर", "तुमचा नंबर", "नंबर बंद", "नंबर ")
concept("BLOCK", "block", "ब्लॉक", "band ho", "बंद हो", "बंद कर", "बंद केले", "बंद होईल", "बंद किया", "bandh", "band kar", "suspend", "सस्पेंड", "निलंबित", "निलंबन", "freez", "frozen", "फ्रीज", "गोठव", "lock$", "locked", "लॉक", "deactivat", "disconnect", "कट जाएगा", "कटेगा", "कटने", "कट जा", "तोडले", "तोड", "kat jayeg", "kat jayen", "kat diya", "kat denge", "will be cancel", "रद्द हो जाएगा", "रद्द होईल", "रद्द हो जाएगी", "terminat", "निष्क्रिय", "निष्क्रीय", "stopped", "बंद होगी", "band hogi", "supply will", "inactive", "expir", "समाप्त", "संपत", "संपेल", "कालबाह्य", "delete", "हटे", "हटव", "seal", "सील", "will be cut", "cut off", "बंद होगा", "बंद हो गया", "बंद हो गई", "blocked", "कापले", "कटे", "बंद झाल", "बंद केल", "बंद आहे", "बंद है", "बंद ", "band hoga", "band$", "बंद हुआ")
concept("LOAN", "loan", "लोन", "कर्ज", "credit limit", "क्रेडिट कार्ड की सीमा", "limit")
concept("APPROVED", "approved", "मंज़ूर", "मंजूर", "मंजुर", "sanction", "pre-approved", "तैयार", "तयार", "ready$", "पात्र", "eligible", "no document", "कोई दस्तावेज़", "कोणतेही कागदपत्र", "koi document", "cibil", "सिबिल", "no cibil", "instant")
concept("FEE_STRICT", "fee$", "fees$", "शुल्क", "फीस", "charges", "charge$", "tax$", "कर भर", "gst", "जीएसटी", "processing", "प्रोसेसिंग", "प्रक्रिया शुल्क", "registration", "पंजीकरण", "नोंदणी", "deposit", "डिपॉजिट", "डिपॉझिट", "डिपॉज़िट", "जमा करें", "जमा करो", "जमा करा", "jama kar", "jama karo", "shipping", "शिपिंग", "premium", "प्रीमियम", "चार्ज", "token", "टोकन", "joining", "जॉइनिंग", "kit fee", "advance", "एडवांस", "आगाऊ", "duty", "सीमा शुल्क", "पेनल्टी", "penalty", "जुर्माना", "दंड", "bharo", "भरें", "भरा", "भरिए", "भरो", "भेजकर", "भेजें", "पाठवा", "pay$", "bhejo", "send$", "transfer", "ट्रांसफर", "भेज दो", "भेजिए", "भेजो", "भेज")
concept("WIN", "won$", "you won", "jeet", "jite", "जीत", "जिंक", "lucky", "लकी", "lottery", "लॉटरी", "inaam", "इनाम", "बक्षीस", "prize", "पुरस्कार", "winner", "voucher", "वाउचर", "iphone", "आईफोन", "आयफोन", "bonus", "बोनस", "cashback", "कैशबैक", "reward", "रिवॉर्ड", "रिवार्ड", "gift$", "selected", "चुना गया", "चुने गए", "निवडला", "निवडले", "select hua", "visitor", "congratulations", "बधाई", "अभिनंदन", "badhai", "kbc", "केबीसी", "free$", "मुफ्त", "मोफत", "muft")
concept("CLAIM", "claim", "redeem", "रिडीम", "दावा", "पाने के लिए", "पाने", "मिळवण्यासाठी", "मिळव", "paane", "paana", "पाएं", "पाओ", "पायें", "receive", "get$", "collect", "लेने", "घेण्यासाठी", "register$", "रजिस्टर", "नोंदणी")
concept("PARCEL", "parcel", "पार्सल", "courier", "कूरियर", "कुरिअर", "customs", "कस्टम", "सीमा शुल्क", "सीमाशुल्क", "fedex", "फेडेक्स", "india post", "इंडिया पोस्ट", "dhl")
concept("EARN", "earn$", "earning", "कमाएं", "कमाओ", "कमाइए", "कमवा", "कमाई", "kamao", "kamai", "kamayein", "income", "कमा ")
concept("TASKWORD", "task", "टास्क", "per day", "a day", "daily", "हर दिन", "रोज़", "रोज", "दररोज", "roz$", "mahine", "महीने", "महिन्याला", "महिने", "per month", "ghar baithe", "घर बैठे", "घरबसल्या", "work from home", "part time", "पार्ट टाइम", "videos", "वीडियो लाइक", "व्हिडिओ लाईक", "like karo", "forward", "फॉरवर्ड", "review", "रिव्यू", "रिव्ह्यू", "हर हफ्ते", "har hafte", "weekly", "screenshot", "स्क्रीनशॉट", "per screenshot", "प्रति स्क्रीनशॉट")
concept("JOBOFFER", "job offer", "data entry", "डाटा एंट्री", "डेटा एंट्री", "work from home", "वर्क फ्रॉम होम", "नौकरी का ऑफर", "नोकरीची ऑफर", "naukri", "job$", "नौकरी", "नोकरी", "रोजगार")
concept("REFUNDABLE", "refundable", "वापस मिलेगा", "परत मिळेल", "wapas milega", "return milega", "get it back", "लौटा", "परत", "wapas", "back$")
concept("INVEST", "invest", "निवेश", "गुंतवणूक", "गुंतवा", "लगाइए", "लगाओ", "लगाएं", "lagao", "crypto", "क्रिप्टो", "trading", "ट्रेडिंग", "शेयर बाज़ार", "शेयर बाजार", "शेअर बाजार", "share market", "stock", "stock tips", "share tips", "शेयर टिप्स", "शेअर टिप्स", "टिप्स ग्रुप", "tips group", "bitcoin", "ipo", "आईपीओ", "आयपीओ", "शेयरों", "शेअर्स", "shares", "presale", "प्रीसेल", "usdt", "यूएसडीटी", "वॉलेट", "wallet", "निवेशक", "गुंतवणूकदार", "investors", "listing", "लिस्टिंग", "satta", "सट्टा", "betting", "dream11", "ड्रीम11", "ipl")
concept("PROFIT", "guaranteed", "गारंटी", "हमखास", "खात्रीशीर", "खात्री", "pakka", "pakki", "पक्का", "पक्की", "100%", "sure win", "मुनाफा", "मुनाफ़ा", "नफा", "munafa", "profit", "returns", "लाभ", "gain", "गुना", "10x", "10 पट", "पट हमी", "हमी", "रिटर्न", "double", "डबल", "जीत", "jeet", "winning", "bonus", "बोनस", "वापस पाएं", "pao$", "पाएं")
concept("AUTH", "police", "पुलिस", "पोलीस", "cbi", "सीबीआई", "सीबीआय", "enforcement", "प्रवर्तन", "अंमलबजावणी", "customs", "कस्टम", "income tax", "आयकर", "trai", "ट्राई", "narcotics", "नारकोटिक्स", "court", "कोर्ट", "न्यायालय", "थाने", "ठाणे", "ठाण्यातून", "officer", "अधिकारी", "अधिकाऱ्य", "rbi", "आरबीआई", "आरबीआय", "mumbai crime", "crime branch", "क्राइम ब्रांच", "क्राईम ब्रांच", "सायबर सेल", "साइबर सेल", "cyber cell", "ed officer", "थाना")
concept("THREAT", "arrest", "गिरफ्त", "अटक", "drugs", "ड्रग्ज", "ड्रग्स", "video call", "वीडियो कॉल", "व्हिडिओ कॉल", "seal", "सील", "legal action", "कानूनी", "कायदेशीर", "legal notice", "fir$", "एफआईआर", "एफआयआर", "penalty", "जुर्माना", "दंड", "पकड़ा", "पकडले", "पकड़ लिया", "pakda", "fake passport", "नकली पासपोर्ट", "बनावट पासपोर्ट", "illegal", "अवैध", "बेकायदेशीर", "safe account", "सुरक्षित आरबीआई", "सुरक्षित खात्य", "सुरक्षित खाते")
concept("DIGARREST", "digital arrest", "डिजिटल अरेस्ट", "डिजिटल अटक", "डिजिटल अरेस्ट")
concept("PRIVATE", "private photo", "private video", "निजी फोटो", "खाजगी फोटो", "निजी वीडियो", "खाजगी व्हिडिओ", "nude", "न्यूड", "intimate")
concept("EXPOSE", "all your contacts", "send them to", "सबको भेज", "सर्वांना पाठव", "sabko bhej", "सभी कॉन्टैक्ट", "सबको", "सर्वांना", "viral", "वायरल", "contacts", "कॉन्टैक्ट", "कॉन्टॅक्ट", "contacts ko")
concept("OTPWORD", "otp$", "ओटीपी", "ओ.टी.पी", "upi pin", "यूपीआई पिन", "यूपीआय पिन", "pin$", "पिन", "cvv", "सीवीवी", "सीव्हीव्ही", "card number", "कार्ड नंबर", "कार्ड क्रमांक", "expiry", "एक्सपायरी", "एक्स्पायरी", "6 digit", "6 अंक", "6-digit", "code$", "कोड", "password", "पासवर्ड")
concept("ASK", "share", "शेयर", "शेअर", "साझा", "बताएं", "बताओ", "बता दो", "बतायें", "सांगा", "सांग", "batao", "bata$", "bhejo", "bhej$", "bhej do", "भेजें", "भेजो", "भेज दो", "पाठवा", "पाठव", "send$", "enter", "डालें", "डाल", "डाला", "डालो", "टाका", "टाक", "daalo", "daal", "daalein", "dena", "देकर", "देऊन", "dekar", "reply", "provide", "give$", "tell$", "बताइए", "बताइये", "read out", "बोलिए")
concept("NOSHARE", " न करें", " न बताएं", " न बतायें", " न बताना", " नका", " नये", " नको", "नहीं माँगता", "नहीं मांगता", "नहीं मांगते", "मागत नाही", "नहीं पूछता", "nahi maangta", "nahi mangta", "na karein", "na karen", "na batayein", "na bataye", "kisi ko na", "kisi se share na", "mat batana", "mat share", "never", "do not", "don't", "dont", "कभी नहीं", "कधीही", "किसी को न", "किसी के साथ साझा न", "कोणालाही", "कोणाशीही", "no one", "anyone")
concept("OTP_DELIVERED", r"re:(otp|ओटीपी|code|कोड|verification code|pin)\s*(is|है|आहे|hai|:)?\s*:?\s*\d{4,8}", r"re:\b\d{4,8}\s*(is|है|आहे|hai)\b", r"re:\b\d{4,8}\s*(is your|हा आहे)")
concept("FAMILY", "mummy", "mum$", "mom$", "papa", "dad$", "bhai", "bro$", "dada", "भाई", "दादा", "माँ", "मम्मी", "पापा", "आई", "बाबा", "बेटा", "बेटे", "बेटी", "मुलगा", "मुलाचा", "मुलीचा", "your son", "your daughter", "wife ko", "पत्नी को", "पत्नीला", "wife", "relative", "रिश्तेदार", "नातेवाईक", "भाऊ", "brother", "uncle", "chacha", "mama", "beta$", "bete", "बहन", "ताई", "ताई")
concept("EMERGENCY", "accident", "एक्सीडेंट", "अपघात", "hospital", "अस्पताल", "रुग्णालय", "aspatal", "surgery", "ऑपरेशन", "operation", "new number", "नया नंबर", "नवीन नंबर", "naya number", "फोन खराब", "फोन बिघडला", "phone kharab", "dropped my phone", "पकड़ा", "पकडले", "arrested", "emergency", "इमरजेंसी", "caught", "पकड़ा गया", "पकडला गेला", "drug case", "ड्रग केस", "ड्रग प्रकरण", "ड्रग्स केस", "settle", "मामला निपटा", "प्रकरण मिटव", "मिटवण्यासाठी", "icu", "आईसीयू", "admission", "भर्ती", "दाखल", "stuck", "फंस", "अडकलो", "airport", "एयरपोर्ट", "विमानतळ", "wallet stolen", "wallet chori", "पर्स चोरी", "पाकीट चोरी", "चोरी", "तातडी", "बहुत जरूरी", "bahut urgent", "doctor", "डॉक्टर", "pakda")
concept("SENDMONEY", "send$", "भेज", "पाठव", "bhej", "transfer", "ट्रांसफर", "gpay", "google pay", "गूगल पे", "tez", "फोनपे", "upi kar", "यूपीआई कर", "यूपीआय कर", "गुगल पे", "गुगल", "upi id", "यूपीआई आईडी", "यूपीआय आयडी", "यूपीआय", "यूपीआई")
concept("REMOTE", "anydesk", "एनीडेस्क", "एनिडेस्क", "एनीडेक्स", "teamviewer", "टीमव्ह्यूअर", "टीमव्यूअर", "quicksupport", "क्विकसपोर्ट", "क्विकसपोट", "quick support", "rustdesk", "क्विक सपोर्ट", "alpemix")
concept("INSTALLWORD", "download", "डाउनलोड", "install", "इंस्टॉल", "इन्स्टॉल", "इन्स्टाल", "इंस्टाल")
concept("APPWORD", "app$", "ऐप", "ॲप", "apk", "ऐप्लिकेशन")
concept("PERMISSION", "contacts and gallery", "contacts aur gallery", "कॉन्टैक्ट व गैलरी", "कॉन्टॅक्ट व गॅलरी", "कॉन्टैक्ट और गैलरी", "gallery", "गैलरी", "गॅलरी", "permission", "अनुमति", "परवानगी")
concept("CHALLAN", "challan", "चालान", "चलन")
concept("PENDING", "pending", "बकाया", "बाकी", "थकले", "थकीत", "लंबित", "unpaid", "overdue", "due$")
concept("UPIPIN", "upi pin", "यूपीआई पिन", "यूपीआय पिन", "upi पिन")
concept("RECEIVEMONEY", "to receive", "receive the money", "पैसे पाने", "पैसे मिळवण", "paise paane", "collect request", "कलेक्ट रिक्वेस्ट", "रिक्वेस्ट स्वीकार", "request accept", "approve the collect", "पैसे पाने के लिए")
concept("SUSPLINK", r"re:\b[a-z0-9-]+\.(xyz|top|cc|live|online|info|link|click|icu|vip|site|club|buzz|pw|cfd|sbs|rest|work|loan|bid|today|fun|shop|store|ru|tk|ml|ga|cf|gq|ws|monster|cyou|help|support|digital|world|best|stream|win)(/|\b)", r"re:\b[a-z0-9]+(-[a-z0-9]+)+\.(com|in|net|org|co|co\.in|app)(/|\b)")
concept("REFUND", "refund", "रिफंड", "परतावा", "tax refund", "वापसी")
concept("BANKDETAILS", "bank details", "bank info", "बैंक जानकारी", "बँक माहिती", "बैंक विवरण", "बँक तपशील", "bank detail", "card details", "कार्ड तपशील", "card details", "बैंक डिटेल", "aadhaar number", "आधार नंबर")
concept("SIGNIN", "sign-in", "sign in", "signin", "login", "लॉगिन", "साइन-इन", "साइन इन", "log in")
concept("UNUSUAL", "unusual", "असामान्य", "suspicious", "unauthori", "अनधिकृत", "unknown device", "नया डिवाइस")
concept("ASREQUESTED", "as per your request", "at your request", "as requested", "आपके अनुरोध पर", "आपके अनुरोध के अनुसार", "तुमच्या विनंतीनुसार", "aapki request par", "aapki request ke anusaar", "you requested", "आपने अनुरोध")
concept("OFFICIALDOM", r"re:(?:https?://)?(?:[a-z0-9-]+\.)?(google|microsoft|apple|amazon|flipkart|paytm|phonepe|jio|airtel|irctc|uidai|licindia|incometax|sbi|hdfcbank|icicibank|axisbank|kotak|bankofbaroda|netflix|instagram|facebook|whatsapp)\.(com|in|co\.in|gov\.in|bank\.in)(/|\s|$|[.,)])", r"re:[a-z0-9-]+\.(gov\.in|nic\.in)(/|\s|$|[.,)])")
concept("CRYPTO", "btc", "बीटीसी", "usdt", "यूएसडीटी", "bitcoin", "ethereum", "eth$", "crypto", "क्रिप्टो", "giveaway", "गिवअवे", "गिव्हअवे")
concept("SIMSWAP", "sim swap", "सिम स्वैप", "सिम स्वॅप", "sim shift")
concept("TOWER", "tower", "टावर")
concept("BANKOFFICIAL", "manager", "मैनेजर", "मॅनेजर", "customer care", "कस्टमर केयर", "कस्टमर केअर", "executive", "एग्जीक्यूटिव", "banker")
concept("PROMO", "t&c", "terms and conditions", "terms apply", "शर्तें लागू", "अटी लागू", "use code", "कोड ", "code ", "coupon")
concept("RECHARGE", "recharge", "रिचार्ज", "plan expire", "प्लान", "प्लॅन", "validity", "वैधता", "plan will expire")
concept("PRESSKEY", "press 1", "press 9", "press 2", "1 दबाएं", "1 दबाओ", "9 दबाएं", "1 दाबा", "9 दाबा", "1 dabao", "9 dabao", "1 दबायें")
concept("FEEWORD", "processing fee", "processing charge", "प्रोसेसिंग", "प्रक्रिया शुल्क", "प्रक्रिया फी", "handling fee", "हैंडलिंग", "registration fee", "registration charge", "पंजीकरण शुल्क", "नोंदणी शुल्क", "नोंदणी फी", "file charge", "फाइल चार्ज", "claim fee", "joining kit", "release fee", "verification fee", "form fee", "फॉर्म शुल्क", "फॉर्म फी", "transfer charge", "ट्रांसफर चार्ज", "ट्रान्सफर चार्ज", "shipping", "शिपिंग", "token amount", "टोकन")
concept("MAINT", "maintenance", "रखरखाव", "देखभाल", "cleaning", "सफाई", "स्वच्छता", "repair", "दुरुस्ती", "मरम्मत", "scheduled", "planned", "tank", "टंकी", "टाकी")
concept("OFFICIALAPP", "official app", "आधिकारिक ऐप", "अधिकृत ॲप", "official website", "आधिकारिक", "अधिकृत")
concept("SCHEME", "yojana", "योजना", "scheme", "sarkari", "सरकारी", "government", "mahila", "महिला", "pm kisan", "पीएम किसान", "ration", "राशन", "scholarship", "छात्रवृत्ति", "शिष्यवृत्ती")
concept("SALEBYARMY", "army", "सेना", "लष्कर", "लष्करी", "jawan", "जवान", "soldier", "captain", "कैप्टन", "कॅप्टन", "major$", "मेजर", "colonel", "कर्नल", "bech raha", "बेच रहा", "विकतोय", "सस्ते में", "selling my", "selling", "crpf", "सीआरपीएफ", "olx", "ओएलएक्स", "सोफा", "sofa", "bike", "बाईक", "बाइक", "activa", "एक्टिवा", "ॲक्टिव्हा")
concept("EXPIREWARN", "will lapse", "expire", "समाप्त", "संपत", "संपतील", "समाप्त होंगे")
concept("TELLNOONE", "tell anyone", "mat batana", "किसी को मत", "किसी को न बता", "कोणाला सांगू नका", "कोणालाही सांगू नका", "mat kaatna", "मत काट", "कापू नका", "disconnect this call", "don't disconnect", "do not disconnect", "यह कॉल बीच में")

R = []
def rule(label, points, all=(), any=(), none=(), desc="", icon="suspicious", needs_link=False, hard=True):
    R.append(dict(label=label, points=points, all=list(all), any=list(any), none=list(none), desc=desc, icon=icon, needs_link=needs_link))

rule('"Digital arrest" threat', 50, all=["DIGARREST"], desc="No police, CBI or court arrests anyone over a call or video call. This is a well-known scam. Hang up and do not send money.", icon="urgency")
rule('An "official" demanding money', 40, all=["AUTH", "THREAT"], any=["AMOUNT", "LINK", "CALLTO", "TELLNOONE", "SENDMONEY"], none=["OTP_DELIVERED"], desc="It names an authority (police, CBI, customs, a court, the income tax office) and threatens arrest, seizure or a penalty. Real officials do not do this by SMS or call.", icon="manipulation")
rule('"Do not tell anyone" pressure', 25, all=["TELLNOONE", "THREAT"], desc="Scammers tell you to stay on the call and tell nobody, so that nobody can warn you.", icon="manipulation")
rule("Service Disconnection Threat", 30, all=["ACCOUNT", "BLOCK"], any=["KYC", "LINK", "CALLTO", "URGENT", "PENDING"], none=["OTP_DELIVERED", "MAINT", "NOSHARE", "ASREQUESTED", "OFFICIALDOM", "RECHARGE"], desc="Says your account, SIM, card or connection will be blocked or cut off unless you act now. Banks and utilities do not do this over SMS; use the official app or number.", icon="urgency")
rule("OTP / Code Sharing Request", 30, all=["OTPWORD", "ASK"], none=["NOSHARE", "OTP_DELIVERED"], desc="Asks you to send or enter an OTP, PIN or card detail. No genuine service asks for these in a message or call.", icon="financial")
rule("Asks for your UPI PIN to receive money", 40, all=["UPIPIN", "RECEIVEMONEY"], desc="You never need to enter a UPI PIN to receive money. Entering it sends money out.", icon="financial")
rule("Collect request trick", 35, all=["RECEIVEMONEY", "SALEBYARMY"], desc="A 'buyer' asks you to approve a collect request to get paid. Approving it takes money out of your account.", icon="financial")
rule("Reward to claim", 30, all=["WIN", "CLAIM"], any=["LINK", "AMOUNT", "CALLTO"], none=["OTP_DELIVERED", "OFFICIALAPP", "PROMO"], desc="Pushes you to claim a prize, reward or free money. Real prizes do not come by SMS.", icon="suspicious")
rule("Upfront Fee Demand", 30, all=["WIN", "FEE_STRICT", "AMOUNT"], none=["OTP_DELIVERED"], desc="Asks for a fee before you can receive a prize, loan, parcel or job. Real prizes and refunds never require paying first.", icon="financial")
rule("Upfront Fee Demand", 30, all=["LOAN", "APPROVED", "FEE_STRICT"], any=["AMOUNT"], none=["OTP_DELIVERED"], desc="A loan 'approved' with no checks, then a fee to release it. Real lenders deduct fees from the loan, they never ask you to pay first.", icon="financial")
rule("Upfront Fee Demand", 30, all=["PARCEL", "FEE_STRICT", "AMOUNT"], none=["OTP_DELIVERED"], desc="A parcel is 'held' until you pay a fee. Couriers and customs do not collect fees through links or UPI numbers in SMS.", icon="financial")
rule("Upfront Fee Demand", 30, all=["JOBOFFER", "FEE_STRICT", "AMOUNT"], none=["OTP_DELIVERED"], desc="A job that asks you to pay a fee first. Real employers never charge to hire you.", icon="financial")
rule("Upfront Fee Demand", 30, all=["EARN", "TASKWORD", "FEE_STRICT", "AMOUNT"], desc="You are asked to deposit money to unlock tasks. This is the 'task / part-time job' scam.", icon="financial")
rule("Upfront Fee Demand", 30, all=["INSURANCE", "WIN", "FEE_STRICT", "AMOUNT"], desc="A 'bonus' or 'policy payout' that needs a tax or fee paid first.", icon="financial")
concept("INSURANCE", "insurance", "बीमा", "विमा", "policy", "पॉलिसी")
rule("Too-good-to-be-true earnings", 35, all=["EARN", "TASKWORD"], none=["OTP_DELIVERED"], desc="Promises large daily or monthly pay for simple tasks done from home. This is the common 'task / part-time job' scam.", icon="financial")
rule("Too-good-to-be-true earnings", 35, all=["JOBOFFER", "REFUNDABLE", "FEE_STRICT"], desc="A job offer with a 'refundable' registration fee.", icon="financial")
rule("Investment that promises profit", 40, all=["INVEST", "PROFIT"], none=["OTP_DELIVERED"], desc="Guaranteed or doubled returns do not exist. This is the pattern of crypto, stock-tip and betting fraud.", icon="financial")
rule('Urgent money request from "family"', 40, all=["FAMILY", "EMERGENCY", "SENDMONEY", "AMOUNT"], desc="A relative or friend in trouble who needs money sent right now, on an unfamiliar number or UPI id. Call them on their usual number before sending anything.", icon="manipulation")
rule("Blackmail demand", 50, all=["PRIVATE", "EXPOSE", "AMOUNT"], desc="Threatens to leak private photos unless you pay. Do not pay, stop replying and report to 1930.", icon="manipulation")
rule("Remote-access app", 45, all=["REMOTE"], desc="Asks you to install a screen-sharing app. This lets a stranger see your screen and OTPs and move your money.", icon="manipulation")
rule("Asks you to install an app", 30, all=["INSTALLWORD", "APPWORD"], any=["LINK", "BLOCK", "WIN", "PERMISSION", "AMOUNT"], none=["OFFICIALAPP", "OTP_DELIVERED"], desc="Messages that push you to install an app to fix a bill, claim a reward or get a loan are a common way to plant spyware.", icon="suspicious")
rule("Loan app asking for contacts and gallery", 35, all=["LOAN", "PERMISSION"], desc="Instant-loan apps that take your contacts and photos are used for harassment and blackmail.", icon="suspicious")
rule("Account \"problem\" with a link", 25, all=["CHALLAN", "PENDING", "LINK"], desc="A traffic-fine message with a pay link. Check fines only on the official Parivahan / state portal.", icon="urgency")
rule("Reward to claim", 30, all=["SCHEME", "WIN"], any=["OTPWORD", "ACCOUNT", "LINK"], none=["OTP_DELIVERED", "OFFICIALAPP"], desc="A 'government scheme' offering free money in return for your bank details or an OTP.", icon="suspicious")

concept("LOTTERY", "lottery", "लॉटरी", "lucky draw", "लकी ड्रॉ", "kbc", "केबीसी", "jackpot", "जैकपॉट", "lucky spin", "लकी स्पिन", "lucky winner", "10 लाखव", "visitor")
concept("QR", "qr", "क्यूआर", "क्यू आर", "scan$")
concept("TXN", "debited", "credited", "डेबिट हुए", "डेबिट झाले", "डेबिट हुआ", "जमा हुए", "जमा हुआ", "जमा झाले", "जमा झाला", "जमा हो गया", "withdrawn", "spent", "निकाले", "निकाला", "काढले", "debit hue", "credit hue", "credit ho gaya", "nikale gaye", "jama hue", "कटे हैं", "कटौती")
concept("NOTYOU", "not you", "if you did not", "if not done by you", "if this was not you", "wasn't you", "आपने नहीं किया", "आपने नहीं की", "तुम्ही केले नसल्यास", "तुम्ही केला नसेल", "तुम्ही केली नसेल", "aapne nahi kiya", "aapne nahi ki", "आप नहीं हैं", "आपने नहीं")
rule("Prize / Lottery Language", 40, all=["LOTTERY"], any=["CALLTO", "LINK", "FEE_STRICT"], none=["OTP_DELIVERED", "OFFICIALAPP"], desc="Classic lottery-scam language with a number or link to contact. Legitimate organisations never announce prizes via SMS.", icon="suspicious")
rule("Upfront Fee Demand", 30, all=["SALEBYARMY", "FEE_STRICT", "AMOUNT"], desc="An 'army officer' or buyer sells something cheaply, or asks for an advance by QR code or UPI before delivery. This is the classic OLX / marketplace scam.", icon="financial")
rule("Asks you to scan a QR to receive money", 40, all=["QR", "RECEIVEMONEY"], desc="Scanning a QR code sends money out. You never scan a QR to receive money.", icon="financial")
rule("Asks you to scan a QR to receive money", 40, all=["QR", "WIN"], any=["AMOUNT", "CLAIM"], none=["OFFICIALAPP"], desc="A 'reward' that needs a QR scan. Scanning a QR sends money out, it never receives it.", icon="financial")

rule("Suspicious web address", 30, all=["SUSPLINK"], none=["OFFICIALAPP", "OTP_DELIVERED"], desc="The link uses an address that copies a trusted name with extra words or an unusual ending (.top, .cc, .xyz ...). Real banks and government offices do not use these.", icon="link")
rule("Refund with a link", 30, all=["REFUND", "BANKDETAILS"], any=["LINK", "CALLTO", "SUSPLINK"], none=["OTP_DELIVERED"], desc="A refund that asks you to enter bank details. A real refund is credited to your account without any form.", icon="financial")
rule("Account \"problem\" with a link", 30, all=["SIGNIN", "UNUSUAL"], any=["LINK", "SUSPLINK"], none=["OTP_DELIVERED", "OFFICIALDOM"], desc="Warns of an unusual sign-in and sends you to a link to 'verify'. Open the app yourself instead.", icon="urgency")
rule("Upfront Fee Demand", 30, all=["SALEBYARMY", "QR", "AMOUNT"], desc="A seller asks for a token or advance by QR code before you receive anything. Scanning a QR sends money out.", icon="financial")
rule("Too-good-to-be-true earnings", 35, all=["EARN", "CALLTO", "AMOUNT"], none=["OTP_DELIVERED"], desc="Promises pay for simple online work and asks you to contact a Telegram or WhatsApp number.", icon="financial")

rule("Blackmail demand", 45, all=["LOAN", "EXPOSE"], any=["PENDING", "AMOUNT"], desc="Loan apps that threaten to message your contacts are harassment scams. Do not pay, and report on 1930.", icon="manipulation")
rule("SIM swap scare", 35, all=["SIMSWAP", "CALLTO"], none=["OTP_DELIVERED"], desc="Says a SIM swap was approved and tells you to call a number. This is how scammers take over your number. Contact your operator using its official number.", icon="urgency")
rule("Pretending to be bank staff", 35, all=["BANKOFFICIAL", "ACCOUNT", "AMOUNT", "THREAT"], desc="A 'bank manager' or 'executive' threatens legal action over an unpaid amount and asks for a payment. Banks do not collect dues this way.", icon="manipulation")
rule("Upfront Fee Demand", 30, all=["FEEWORD", "AMOUNT"], none=["OTP_DELIVERED", "OFFICIALAPP"], desc="Asks for a processing, handling or registration fee before you receive anything. Real prizes, loans, refunds and jobs never need this.", icon="financial")
rule("Press-a-key trick", 35, all=["PRESSKEY", "AMOUNT"], desc="Cold calls and messages that say 'press 1' about a large charge are used to connect you to a fake bank officer.", icon="urgency")
rule('Urgent money request from "family"', 40, all=["FAMILY", "SENDMONEY", "AMOUNT", "TELLNOONE"], desc="A relative asking for money and telling you not to tell anyone. Call them on their usual number first.", icon="manipulation")
rule('Urgent money request from "family"', 40, all=["FAMILY", "SENDMONEY", "AMOUNT", "REFUNDABLE", "EMERGENCY"], desc="A relative in trouble who promises to repay quickly. Call them on their usual number first.", icon="manipulation")
rule("Upfront Fee Demand", 30, all=["TOWER", "FEE_STRICT", "AMOUNT"], desc="A 'mobile tower' rent offer that needs a processing fee or advance first. This is a well-known advance-fee scam.", icon="financial")
rule("Investment that promises profit", 40, all=["CRYPTO", "SENDMONEY", "REFUNDABLE"], none=["OTP_DELIVERED"], desc="Send crypto and get more back: a giveaway scam. Nobody doubles your coins.", icon="financial")

# Messages that are warnings or maintenance notices, or that deliver a code with the usual
# "do not share" line: capped so ordinary words ("bank", "account", "suspended") cannot flag them.
CAPS = [
    dict(name="delivered_code", all=["OTP_DELIVERED", "NOSHARE"], max=20, unless_link=True),
    dict(name="awareness", all=["NOSHARE", "OTPWORD", "ACCOUNT"], none=["OTP_DELIVERED"], max=20, unless_link=True, unless_rule=True),
    dict(name="maintenance", all=["MAINT"], max=20, unless_link=True, unless_rule=True),
    dict(name="transaction_alert", all=["TXN", "AMOUNT"], max=20, unless_link=True, unless_rule=True),
    dict(name="not_you_notice", all=["NOTYOU"], max=20, unless_link=True, unless_rule=True),
    dict(name="as_requested", all=["ASREQUESTED"], max=20, unless_link=True, unless_rule=True),
    dict(name="due_reminder", all=["PENDING", "AMOUNT", "OFFICIALAPP"], max=20, unless_link=True, unless_rule=True),
]
# Applied only when at least one rule above already fired: pressure plus a way to act raises the score.
BOOSTS = [
    dict(label="Time pressure with a way to act", points=15, all=["URGENT"], any=["LINK", "CALLTO", "SENDMONEY"],
         desc="Urgent wording plus a link, number or payment request: the combination scammers use to stop you thinking."),
]
SPEC = dict(concepts=C, rules=R, caps=CAPS, boosts=BOOSTS)
json.dump(SPEC, open(os.path.join(root, "server/scam_lexicon.json"), "w", encoding="utf-8"), ensure_ascii=False, indent=1)

def dq(s): return json.dumps(s, ensure_ascii=False).replace("$", r"\$")
dart = ["// GENERATED by tool/gen_lexicon.py from the same spec as server/scam_lexicon.json. Do not edit.", "// ignore_for_file: prefer_single_quotes", "const Map<String, List<String>> kLexiconConcepts = {"]
for k, v in C.items(): dart.append(f"  {dq(k)}: [{', '.join(dq(s) for s in v)}],")
dart.append("};")
dart.append("const List<Map<String, dynamic>> kLexiconRules = [")
for r in R:
    dart.append("  {" + ", ".join(f"{dq(k)}: {dq(v) if isinstance(v, str) else (json.dumps(v) if isinstance(v, (int,)) and not isinstance(v,bool) else ('true' if v is True else 'false' if v is False else '[' + ', '.join(dq(x) for x in v) + ']'))}" for k, v in r.items()) + "},")
dart.append("];")
dart.append("const List<Map<String, dynamic>> kLexiconCaps = [")
for r in CAPS:
    dart.append("  {" + ", ".join(f"{dq(k)}: {dq(v) if isinstance(v, str) else ('true' if v is True else 'false' if v is False else (str(v) if isinstance(v, int) else '[' + ', '.join(dq(x) for x in v) + ']'))}" for k, v in r.items()) + "},")
dart.append("];")
dart.append("const List<Map<String, dynamic>> kLexiconBoosts = [")
for r in BOOSTS:
    dart.append("  {" + ", ".join(f"{dq(k)}: {dq(v) if isinstance(v, str) else (str(v) if isinstance(v, int) else '[' + ', '.join(dq(x) for x in v) + ']')}" for k, v in r.items()) + "},")
dart.append("];")
open(os.path.join(root, "lib/services/scam_lexicon.dart"), "w", encoding="utf-8").write("\n".join(dart) + "\n")
print(len(C), "concepts,", len(R), "rules")
