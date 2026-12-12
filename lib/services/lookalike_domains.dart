// lib/services/lookalike_domains.dart
//
// Look-alike web addresses: micrisoft.com, paypa1-secure.com,
// sbi.co.in.verify-login.top.
//
// Scammers register a domain that reads like a real brand at a glance. This
// finds them with no network and no AI, so a phone that cannot reach the
// server still gives the right answer. The server has the same logic in
// server/lookalike.py; test/lookalike_domains_test.dart and
// server/test_lookalike.py hold the same cases so the two stay equal.

class _Brand {
  final String name;
  final Set<String> official;
  const _Brand(this.name, this.official);
}

class LookalikeHit {
  /// 'lookalike' | 'subdomain' | 'brand_name'
  final String kind;
  final String brand;
  final String name;
  final String host;
  final String official;
  const LookalikeHit(
    this.kind,
    this.brand,
    this.name,
    this.host,
    this.official,
  );

  /// (label, plain-words description, points) for a finding.
  (String, String, int) describe() {
    switch (kind) {
      case 'lookalike':
        return (
          'Look-alike web address',
          '$host is spelled to look like $name ($official), but it is not '
              'their site. Scammers copy a trusted name with one letter changed.',
          70,
        );
      case 'subdomain':
        return (
          'Fake web address',
          "$host starts with $name's name, but the real site is the end of the "
              'address, and that is not theirs.',
          65,
        );
      default:
        return (
          'Not the real site',
          '$host uses the name $name but is not their site ($official).',
          60,
        );
    }
  }
}

class LookalikeDomains {
  LookalikeDomains._();

  static const Map<String, _Brand> _brands = {
    'microsoft': _Brand('Microsoft', {
      'bing.com',
      'live.com',
      'microsoft.com',
      'microsoftonline.com',
      'msn.com',
      'office.com',
      'outlook.com',
      'skype.com',
      'windows.com',
      'xbox.com',
    }),
    'google': _Brand('Google', {
      'android.com',
      'g.co',
      'gmail.com',
      'goo.gl',
      'google.co.in',
      'google.com',
      'googleapis.com',
      'googleusercontent.com',
      'gstatic.com',
      'withgoogle.com',
      'youtube.com',
    }),
    'apple': _Brand('Apple', {'apple.com', 'icloud.com', 'me.com'}),
    'amazon': _Brand('Amazon', {
      'a.co',
      'amazon.co.uk',
      'amazon.com',
      'amazon.in',
      'amazonaws.com',
      'amzn.in',
      'amzn.to',
    }),
    'flipkart': _Brand('Flipkart', {'fkrt.it', 'flipkart.com', 'myntra.com'}),
    'paypal': _Brand('PayPal', {'paypal.com', 'paypal.me'}),
    'paytm': _Brand('Paytm', {
      'paytm.com',
      'paytm.in',
      'paytm.me',
      'paytmbank.com',
    }),
    'phonepe': _Brand('PhonePe', {'phon.pe', 'phonepe.com'}),
    'sbi': _Brand('State Bank of India', {
      'onlinesbi.com',
      'onlinesbi.sbi',
      'sbi.bank.in',
      'sbi.co.in',
      'sbi.sbi',
      'sbicard.com',
      'sbilife.co.in',
      'sbiyono.sbi',
      'yonosbi.com',
    }),
    'hdfc': _Brand('HDFC Bank', {
      'hdfc.com',
      'hdfcbank.com',
      'hdfcbank.net',
      'hdfcergo.com',
      'hdfclife.com',
    }),
    'hdfcbank': _Brand('HDFC Bank', {
      'hdfc.com',
      'hdfcbank.com',
      'hdfcbank.net',
      'hdfcergo.com',
      'hdfclife.com',
    }),
    'icici': _Brand('ICICI Bank', {
      'icici.com',
      'icicibank.com',
      'icicilombard.com',
      'iciciprulife.com',
    }),
    'icicibank': _Brand('ICICI Bank', {
      'icici.com',
      'icicibank.com',
      'icicilombard.com',
      'iciciprulife.com',
    }),
    'axisbank': _Brand('Axis Bank', {'axis.bank.in', 'axisbank.com'}),
    'kotak': _Brand('Kotak Mahindra Bank', {
      'kotak.bank.in',
      'kotak.com',
      'kotk.in',
    }),
    'pnb': _Brand('Punjab National Bank', {
      'netpnb.com',
      'pnb.bank.in',
      'pnbindia.in',
    }),
    'irctc': _Brand('IRCTC', {'irctc.co.in', 'irctc.com'}),
    'uidai': _Brand('UIDAI (Aadhaar)', {'uidai.gov.in'}),
    'npci': _Brand('NPCI', {'npci.org.in'}),
    'netflix': _Brand('Netflix', {'netflix.com', 'nflx.com'}),
    'facebook': _Brand('Facebook', {
      'facebook.com',
      'fb.com',
      'fb.me',
      'messenger.com',
    }),
    'instagram': _Brand('Instagram', {'instagr.am', 'instagram.com'}),
    'whatsapp': _Brand('WhatsApp', {'wa.me', 'whatsapp.com', 'whatsapp.net'}),
    'linkedin': _Brand('LinkedIn', {'linkedin.com', 'lnkd.in'}),
    'twitter': _Brand('X (Twitter)', {'t.co', 'twitter.com', 'x.com'}),
    'telegram': _Brand('Telegram', {'t.me', 'telegram.me', 'telegram.org'}),
    'jio': _Brand('Jio', {'jio.com', 'jiocinema.com', 'ril.com'}),
    'airtel': _Brand('Airtel', {'airtel.com', 'airtel.in'}),
    'dhl': _Brand('DHL', {'dhl.co.in', 'dhl.com'}),
    'fedex': _Brand('FedEx', {'fedex.com'}),
    'bluedart': _Brand('Blue Dart', {'bluedart.com'}),
    'indiapost': _Brand('India Post', {'indiapost.gov.in'}),
    'swiggy': _Brand('Swiggy', {'swiggy.com', 'swiggy.in'}),
    'zomato': _Brand('Zomato', {'zomato.com'}),
    'truecaller': _Brand('Truecaller', {'truecaller.com'}),
    'binance': _Brand('Binance', {'binance.com'}),
    'coinbase': _Brand('Coinbase', {'coinbase.com'}),
  };

  /// Words scammers bolt onto a brand name to look official.
  static const Set<String> _boltOns = {
    'account',
    'alert',
    'app',
    'bank',
    'banking',
    'billing',
    'care',
    'claim',
    'customercare',
    'help',
    'helpdesk',
    'id',
    'india',
    'kyc',
    'login',
    'mail',
    'netbanking',
    'offer',
    'offers',
    'official',
    'online',
    'otp',
    'pay',
    'payment',
    'payments',
    'recovery',
    'refund',
    'reward',
    'rewards',
    'secure',
    'security',
    'service',
    'services',
    'signin',
    'support',
    'update',
    'verification',
    'verify',
    'wallet',
  };

  static final RegExp _hostRe = RegExp(
    r'(?<![a-z0-9.-])((?:[a-z0-9](?:[a-z0-9-]*[a-z0-9])?\.)+(?:com|net|org|in|co|io|top|xyz|info|biz|online|site|live|app|club|shop|store|link|click|support|help|vip|icu|cc|me|us|uk|ru|cn|tk|ml|ga|cf|gq|pw|ws|buzz|fun|work|cyou|rest|sbs|today|world|life|page|cloud|digital|email|services|ltd|bank|gov|edu|ac|nic|dev|sbi|pe))(?![a-z0-9-])',
    caseSensitive: false,
  );

  static const Set<String> _secondLevel = {
    'co',
    'com',
    'org',
    'net',
    'gov',
    'ac',
    'nic',
    'edu',
    'bank',
  };

  static String registrable(String host) {
    final labels = host
        .toLowerCase()
        .replaceAll(RegExp(r'^\.+|\.+$'), '')
        .split('.');
    if (labels.length >= 3 &&
        labels.last.length == 2 &&
        _secondLevel.contains(labels[labels.length - 2])) {
      return labels.sublist(labels.length - 3).join('.');
    }
    return labels.sublist(labels.length < 2 ? 0 : labels.length - 2).join('.');
  }

  static String _normalize(String s) {
    const leet = {'0': 'o', '1': 'l', '3': 'e', '4': 'a', '5': 's', r'$': 's'};
    final b = StringBuffer();
    for (final ch in s.toLowerCase().split('')) {
      b.write(leet[ch] ?? ch);
    }
    return b.toString().replaceAll('rn', 'm').replaceAll('vv', 'w');
  }

  static int _distance(String a, String b) {
    var prev = List<int>.generate(b.length + 1, (i) => i);
    for (var i = 1; i <= a.length; i++) {
      final cur = <int>[i];
      for (var j = 1; j <= b.length; j++) {
        final sub = prev[j - 1] + (a[i - 1] == b[j - 1] ? 0 : 1);
        final del = prev[j] + 1;
        final ins = cur[j - 1] + 1;
        cur.add([sub, del, ins].reduce((x, y) => x < y ? x : y));
      }
      prev = cur;
    }
    return prev.last;
  }

  static bool _isOfficial(String rd) {
    if (rd.endsWith('.gov.in') ||
        rd.endsWith('.nic.in') ||
        rd.endsWith('.ac.in') ||
        rd.endsWith('.edu.in')) {
      return true;
    }
    return _brands.values.any((b) => b.official.contains(rd));
  }

  static LookalikeHit? checkHost(String hostIn) {
    final host = hostIn.toLowerCase().replaceAll(RegExp(r'^\.+|\.+$'), '');
    final rd = registrable(host);
    if (_isOfficial(rd)) return null;
    final sld = rd.split('.').first;
    final subLabels = host == rd
        ? <String>[]
        : host
              .substring(0, host.length - rd.length)
              .replaceAll(RegExp(r'^\.+|\.+$'), '')
              .split('.');

    LookalikeHit hit(String token, String kind) {
      final b = _brands[token]!;
      final official = b.official.toList()..sort();
      return LookalikeHit(kind, token, b.name, host, official.first);
    }

    final tokens = sld
        .split(RegExp(r'[-_]'))
        .where((t) => t.isNotEmpty)
        .toList();
    final norms = [for (final t in tokens) _normalize(t)];

    for (final token in _brands.keys) {
      for (var i = 0; i < tokens.length; i++) {
        final raw = tokens[i];
        final norm = norms[i];
        if (raw != token && norm == token) return hit(token, 'lookalike');
        if (token.length >= 5 &&
            raw != token &&
            (raw.length - token.length).abs() <= 2) {
          final limit = token.length <= 7 ? 1 : 2;
          final d = _distance(norm, token);
          if (d > 0 && d <= limit) return hit(token, 'lookalike');
        }
      }
    }
    final joined = _normalize(sld.replaceAll('-', ''));
    for (final token in _brands.keys) {
      if (tokens.contains(token)) return hit(token, 'brand_name');
      for (final bolt in _boltOns) {
        if (joined == token + bolt || joined == bolt + token) {
          return hit(token, 'brand_name');
        }
      }
      if (subLabels.any((l) => _normalize(l) == token)) {
        return hit(token, 'subdomain');
      }
    }
    return null;
  }

  static List<String> findHosts(String text) {
    final seen = <String>[];
    for (final m in _hostRe.allMatches(text)) {
      final h = m.group(1)!.toLowerCase();
      if (!seen.contains(h)) seen.add(h);
    }
    return seen;
  }

  /// Look-alike hits in [text]. A one-letter look-alike of a brand in
  /// [ignoreBrands] is skipped: a bank's own SMS often carries its own short
  /// link (kotk.in from "KOTAKD"). Fake sub-domains and "brand-secure-login"
  /// style addresses are never skipped.
  static List<LookalikeHit> find(
    String text, {
    Set<String> ignoreBrands = const {},
  }) => [
    for (final h in findHosts(text))
      if (checkHost(h) case final hit?
          when !(hit.kind == 'lookalike' && ignoreBrands.contains(hit.brand)))
        hit,
  ];

  /// The brands a registered sender ID speaks for: "JD-KOTAKD-S" -> kotak,
  /// "VM-HDFCBK" -> hdfc and hdfcbank. A brand matches when the sender name
  /// contains its first four letters.
  static Set<String> brandsForSender(String? sender) {
    if (sender == null) return const {};
    final m = RegExp(
      r'^[A-Za-z]{2}-([A-Za-z0-9]{3,9})(?:-[A-Za-z])?$',
    ).firstMatch(sender.trim());
    if (m == null) return const {};
    final name = m.group(1)!.toLowerCase();
    return {
      for (final t in _brands.keys)
        if (t.length >= 4 && name.contains(t.substring(0, 4))) t,
    };
  }
}
