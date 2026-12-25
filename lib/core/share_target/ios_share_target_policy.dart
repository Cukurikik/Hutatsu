/// PubDev14 — `receive_sharing_intent` iOS: PURE adoption policy.
///
/// Hutatsu already ships its own Share Extension (R75:
/// `ios/ShareExtension`, App Group inbox, gated classification in
/// Dart). This file does NOT add the package, a second extension,
/// or any UI. It is the closed adoption contract a future wiring
/// round must satisfy before the package may replace or sit beside
/// the native extension:
///
/// * The gate is CLOSED by default: every decision is "keep the
///   native Share Extension", exactly today's behaviour.
/// * Half-on is impossible. An open gate missing the exact pin
///   (same pin as the Android round), a verified licence, an
///   offline resolve proof, a value verdict over the native
///   extension, the owner-provisioned App Group, or a real-device
///   iOS test is a refusal with a reason, never partial activation.
/// * Two live extensions are forbidden: adopting the package while
///   the native Share Extension stays embedded would show two
///   "share to Hutatsu" targets, so that combination is refused.
/// * The extension stays dumb and offline: it may only park a
///   capped text/URL payload in the App Group inbox for the main
///   app to classify. No network fetch, no credentials or tokens
///   in the shared container, no content in logs, consume-once.
/// * Identity not loaded in the main app parks in memory only;
///   incognito or opt-out refuses delivery, and a parked share is
///   re-checked against the identity that finally loads.
library;

/// Why an adoption or delivery decision was refused.
enum IosShareTargetRefusal {
  gateClosed,
  pinNotExact,
  licenceUnverified,
  resolveUnproven,
  valueUnproven,
  appGroupUnprovisioned,
  deviceTestMissing,
  dualExtension,
  unsupportedAttachment,
  oversize,
  malformed,
  credentialUrl,
  privateHostUrl,
  networkInExtension,
  identityNotLoaded,
  incognito,
  optedOut,
  alreadyConsumed,
}

/// What the caller may do with a shared item.
enum IosShareTargetAction {
  keepNativeExtension,
  parkInAppGroupInbox,
  deliverText,
  deliverUrl,
  parkInMemory,
  refuse,
}

/// Immutable adoption evidence. All defaults are the unproven
/// state, so the default configuration cannot open.
class IosShareTargetAdoption {
  const IosShareTargetAdoption({
    this.gateOpen = false,
    this.pin,
    this.licenceVerified = false,
    this.resolveProvenOffline = false,
    this.valueOverNativeProven = false,
    this.appGroupProvisionedByOwner = false,
    this.deviceTestPassed = false,
    this.nativeExtensionRemoved = false,
  });

  /// Same exact pin as the Android round (PubDev13); a different
  /// pin per platform is a new round, not a silent drift.
  static const String requiredPin = '1.9.0';

  final bool gateOpen;
  final String? pin;
  final bool licenceVerified;
  final bool resolveProvenOffline;
  final bool valueOverNativeProven;

  /// App Group + entitlements are owner-provisioned in the Apple
  /// developer account; code alone can never prove this.
  final bool appGroupProvisionedByOwner;
  final bool deviceTestPassed;

  /// True only when the native Share Extension target is removed
  /// in the same change that enables the package.
  final bool nativeExtensionRemoved;

  /// First refusal blocking adoption, or null when fully proven.
  IosShareTargetRefusal? get adoptionRefusal {
    if (!gateOpen) return IosShareTargetRefusal.gateClosed;
    if (pin != requiredPin) return IosShareTargetRefusal.pinNotExact;
    if (!licenceVerified) return IosShareTargetRefusal.licenceUnverified;
    if (!resolveProvenOffline) {
      return IosShareTargetRefusal.resolveUnproven;
    }
    if (!valueOverNativeProven) {
      return IosShareTargetRefusal.valueUnproven;
    }
    if (!appGroupProvisionedByOwner) {
      return IosShareTargetRefusal.appGroupUnprovisioned;
    }
    if (!deviceTestPassed) return IosShareTargetRefusal.deviceTestMissing;
    if (!nativeExtensionRemoved) {
      return IosShareTargetRefusal.dualExtension;
    }
    return null;
  }

  bool get adoptionAllowed => adoptionRefusal == null;
}

/// Attachment kinds the extension activation rule may declare.
/// Closed on purpose: images/files/movies are not share-target
/// input until a separate hash+consent import gate exists.
enum IosShareAttachment { text, url, image, file, movie }

/// One item handed from the extension to the main app. Content is
/// inspected for shape only; callers must not log [text].
class IosSharePayload {
  const IosSharePayload({
    required this.attachment,
    this.text,
    this.consumed = false,
    this.extensionFetchedNetwork = false,
  });

  /// Extension memory is tightly capped by iOS; the inbox payload
  /// stays far below it and oversize is refused whole, not cut.
  static const int maxTextLength = 8192;
  static const int maxUrlLength = 2048;

  final IosShareAttachment attachment;
  final String? text;
  final bool consumed;

  /// True if the extension itself fetched anything over the
  /// network; that payload is tainted and always refused.
  final bool extensionFetchedNetwork;
}

/// Main-app context at delivery time.
class IosShareContext {
  const IosShareContext({
    this.identityLoaded = false,
    this.incognito = false,
    this.optedOut = false,
  });

  final bool identityLoaded;
  final bool incognito;
  final bool optedOut;
}

/// A decision: an action plus the refusal when refused/parked.
class IosShareDecision {
  const IosShareDecision(this.action, [this.refusal]);

  final IosShareTargetAction action;
  final IosShareTargetRefusal? refusal;
}

bool _isPrivateHost(String host) {
  // Siklus268: dot-equivalent IDNA UTS46
  // (。U+3002 / ．U+FF0E / ｡U+FF61) + fullwidth
  // ASCII dipetakan resolver ke titik/ASCII,
  // tetapi Uri.host percent-encode UTF-8-nya
  // sehingga 127。0。0。1 / localhost。 dulu
  // lolos penilaian privat. Normalisasi dulu
  // (decode percent aman, gagal = apa adanya),
  // penilaian sesudahnya tidak berubah.
  var raw = host;
  try {
    raw = Uri.decodeComponent(host);
  } catch (_) {
    // Bentuk percent rusak: nilai apa adanya.
  }
  final mapped = String.fromCharCodes(raw.runes.map((rune) {
    if (rune == 0x3002 || rune == 0xff0e || rune == 0xff61) {
      return 0x2e;
    }
    if (rune >= 0xff01 && rune <= 0xff5e) return rune - 0xfee0;
    return rune;
  }));
  var h = mapped.toLowerCase();
  // Siklus245: trailing dot berapa pun dinormalisasi dan
  // subdomain *.localhost ikut loopback (RFC 6761), bukan
  // hanya localhost persis.
  while (h.endsWith('.')) {
    h = h.substring(0, h.length - 1);
  }
  // Siklus246: home.arpa (RFC 8375 jaringan rumah) dan
  // internal (reservasi privat ICANN) ikut privat, suffix
  // persis saja; rentang v4/v6 tidak diperluas.
  if (h == 'localhost' ||
      h.endsWith('.localhost') ||
      // Siklus262: bare local/lan label tunggal
      // (.local mDNS RFC 6762 special-use) sama
      // privatnya dengan suffix .local/.lan yang
      // sudah refuse; local.com/lan.com dan
      // local.example.com tetap publik.
      h == 'local' ||
      h.endsWith('.local') ||
      h == 'lan' ||
      h.endsWith('.lan') ||
      h == 'home.arpa' ||
      h.endsWith('.home.arpa') ||
      h == 'internal' ||
      h.endsWith('.internal') ||
      // Siklus257: .onion (RFC 7686 special-use, nama
      // layanan tersembunyi Tor) bukan host DNS
      // global, suffix persis saja.
      h == 'onion' ||
      h.endsWith('.onion') ||
      // Siklus258: .alt (RFC 9476 special-use, ruang
      // nama alternatif) bukan host DNS global,
      // suffix persis saja.
      h == 'alt' ||
      h.endsWith('.alt') ||
      // Siklus259: .test/.invalid/.example (RFC 6761
      // special-use, TLD cadangan) bukan host DNS
      // global, suffix persis saja; example.com
      // tetap publik.
      h == 'test' ||
      h.endsWith('.test') ||
      h == 'invalid' ||
      h.endsWith('.invalid') ||
      h == 'example' ||
      h.endsWith('.example') ||
      // Siklus261: .arpa (RFC 3172 infrastruktur
      // reverse-DNS in-addr.arpa/ip6.arpa) bukan host
      // DNS global, suffix persis saja; arpa.com dan
      // arpa.example.com tetap publik.
      h == 'arpa' ||
      h.endsWith('.arpa') ||
      // Siklus269: TLD home/corp/mail tak
      // terdelegasi (name-collision, dipakai
      // jaringan privat) sama privatnya dengan
      // .lan/.local/.internal, suffix persis
      // saja; home.com/corp.com/mail.com dan
      // foo.home.example.com tetap publik.
      h == 'home' ||
      h.endsWith('.home') ||
      h == 'corp' ||
      h.endsWith('.corp') ||
      h == 'mail' ||
      h.endsWith('.mail') ||
      // Siklus270: TLD intranet/localdomain tak
      // terdelegasi (dipakai jaringan privat,
      // localdomain search-domain router klasik)
      // sama privatnya dengan .lan/.local/
      // .internal/home/corp/mail, suffix persis
      // saja; intranet.com/localdomain.com dan
      // foo.intranet.example.com tetap publik.
      h == 'intranet' ||
      h.endsWith('.intranet') ||
      h == 'localdomain' ||
      h.endsWith('.localdomain') ||
      // Siklus271: TLD private/vpn tak terdelegasi
      // (dipakai jaringan privat/VPN) sama
      // privatnya dengan intranet/localdomain,
      // suffix persis saja; private.com/vpn.com
      // dan foo.private.example.com tetap publik.
      h == 'private' ||
      h.endsWith('.private') ||
      h == 'vpn' ||
      h.endsWith('.vpn') ||
      // Siklus272: TLD domain/workgroup tak
      // terdelegasi (suffix privat AD/workgroup)
      // sama privatnya dengan private/vpn, suffix
      // persis saja; domain.com/workgroup.com dan
      // foo.domain.example.com tetap publik.
      h == 'domain' ||
      h.endsWith('.domain') ||
      h == 'workgroup' ||
      h.endsWith('.workgroup') ||
      // Siklus273: namespace layanan tersembunyi
      // i2p/exit tak terdelegasi sama
      // non-globalnya dengan onion/alt, suffix
      // persis saja; i2p.com/exit.com dan
      // foo.i2p.example.com tetap publik.
      h == 'i2p' ||
      h.endsWith('.i2p') ||
      h == 'exit' ||
      h.endsWith('.exit') ||
      // Siklus274: namespace alternatif bit/eth tak
      // terdelegasi (Namecoin/ENS) sama
      // non-globalnya dengan onion/alt/i2p, suffix
      // persis saja; bit.com/eth.com dan
      // foo.bit.example.com tetap publik.
      h == 'bit' ||
      h.endsWith('.bit') ||
      h == 'eth' ||
      h.endsWith('.eth') ||
      // Siklus275: namespace alternatif gnu/zkey tak
      // terdelegasi (GNU Name System) sama
      // non-globalnya dengan onion/alt/i2p/bit/eth,
      // suffix persis saja; gnu.com/zkey.com dan
      // foo.gnu.example.com tetap publik.
      h == 'gnu' ||
      h.endsWith('.gnu') ||
      h == 'zkey' ||
      h.endsWith('.zkey') ||
      // Siklus276: namespace alternatif bazar/
      // coin/emc/lib/nxt/p2p tak terdelegasi
      // (Emercoin/alt-DNS) sama non-globalnya
      // dengan bit/eth/gnu/zkey, suffix persis
      // saja; x.com dan foo.x.example.com
      // tetap publik.
      h == 'bazar' ||
      h.endsWith('.bazar') ||
      h == 'coin' ||
      h.endsWith('.coin') ||
      h == 'emc' ||
      h.endsWith('.emc') ||
      h == 'lib' ||
      h.endsWith('.lib') ||
      h == 'nxt' ||
      h.endsWith('.nxt') ||
      h == 'p2p' ||
      h.endsWith('.p2p') ||
      // Siklus277: namespace alternatif OpenNIC
      // geek/indy/micro/null/oss/parody/free/
      // dyn/o tak terdelegasi ICANN sama
      // non-globalnya dengan bazar/coin/emc/
      // lib/nxt/p2p, suffix persis saja;
      // x.com dan foo.x.example.com tetap
      // publik.
      h == 'geek' ||
      h.endsWith('.geek') ||
      h == 'indy' ||
      h.endsWith('.indy') ||
      h == 'micro' ||
      h.endsWith('.micro') ||
      h == 'null' ||
      h.endsWith('.null') ||
      h == 'oss' ||
      h.endsWith('.oss') ||
      h == 'parody' ||
      h.endsWith('.parody') ||
      h == 'free' ||
      h.endsWith('.free') ||
      h == 'dyn' ||
      h.endsWith('.dyn') ||
      h == 'o' ||
      h.endsWith('.o') ||
      // Siklus278: namespace alternatif
      // Unstoppable/SNS crypto/nft/x/wallet/
      // bitcoin/888/dao/blockchain/zil/sol tak
      // terdelegasi ICANN sama non-globalnya
      // dengan OpenNIC siklus277, suffix persis
      // saja; x.com dan foo.x.example.com tetap
      // publik.
      h == 'crypto' ||
      h.endsWith('.crypto') ||
      h == 'nft' ||
      h.endsWith('.nft') ||
      h == 'x' ||
      h.endsWith('.x') ||
      h == 'wallet' ||
      h.endsWith('.wallet') ||
      h == 'bitcoin' ||
      h.endsWith('.bitcoin') ||
      h == '888' ||
      h.endsWith('.888') ||
      h == 'dao' ||
      h.endsWith('.dao') ||
      h == 'blockchain' ||
      h.endsWith('.blockchain') ||
      h == 'zil' ||
      h.endsWith('.zil') ||
      h == 'sol' ||
      h.endsWith('.sol') ||
      // Siklus279: namespace alternatif tez/hns/
      // fio/near/bnb/arb/lens/polygon/unstoppable
      // tak terdelegasi ICANN sama non-globalnya
      // dengan Unstoppable siklus278, suffix
      // persis saja; tez.com dan
      // foo.tez.example.com tetap publik.
      h == 'tez' ||
      h.endsWith('.tez') ||
      h == 'hns' ||
      h.endsWith('.hns') ||
      h == 'fio' ||
      h.endsWith('.fio') ||
      h == 'near' ||
      h.endsWith('.near') ||
      h == 'bnb' ||
      h.endsWith('.bnb') ||
      h == 'arb' ||
      h.endsWith('.arb') ||
      h == 'lens' ||
      h.endsWith('.lens') ||
      h == 'polygon' ||
      h.endsWith('.polygon') ||
      h == 'unstoppable' ||
      h.endsWith('.unstoppable') ||
      // Siklus280: namespace alternatif ton/sats/
      // kred/bch/doge/dot/atom/chan/bbs/fur tak
      // terdelegasi ICANN sama non-globalnya
      // dengan siklus279, suffix persis saja;
      // ton.com dan foo.ton.example.com tetap publik.
      h == 'ton' ||
      h.endsWith('.ton') ||
      h == 'sats' ||
      h.endsWith('.sats') ||
      h == 'kred' ||
      h.endsWith('.kred') ||
      h == 'bch' ||
      h.endsWith('.bch') ||
      h == 'doge' ||
      h.endsWith('.doge') ||
      h == 'dot' ||
      h.endsWith('.dot') ||
      h == 'atom' ||
      h.endsWith('.atom') ||
      h == 'chan' ||
      h.endsWith('.chan') ||
      h == 'bbs' ||
      h.endsWith('.bbs') ||
      h == 'fur' ||
      h.endsWith('.fur') ||
      // Siklus281: namespace alternatif gopher/
      // libre/pirate/ku/ti/uu/dn42/mesh/uucp/
      // bitnet tak terdelegasi ICANN sama
      // non-globalnya dengan siklus280, suffix
      // persis saja; gopher.com dan
      // foo.gopher.example.com tetap publik.
      h == 'gopher' ||
      h.endsWith('.gopher') ||
      h == 'libre' ||
      h.endsWith('.libre') ||
      h == 'pirate' ||
      h.endsWith('.pirate') ||
      h == 'ku' ||
      h.endsWith('.ku') ||
      h == 'ti' ||
      h.endsWith('.ti') ||
      h == 'uu' ||
      h.endsWith('.uu') ||
      h == 'dn42' ||
      h.endsWith('.dn42') ||
      h == 'mesh' ||
      h.endsWith('.mesh') ||
      h == 'uucp' ||
      h.endsWith('.uucp') ||
      h == 'bitnet' ||
      h.endsWith('.bitnet') ||
      // Siklus282: namespace alternatif btc/stx/
      // algo/apt/sui/dnsroot/opennic/handshake/
      // root/cyber tak terdelegasi ICANN sama
      // non-globalnya dengan siklus281, suffix
      // persis saja; btc.com dan
      // foo.btc.example.com tetap publik.
      h == 'btc' ||
      h.endsWith('.btc') ||
      h == 'stx' ||
      h.endsWith('.stx') ||
      h == 'algo' ||
      h.endsWith('.algo') ||
      h == 'apt' ||
      h.endsWith('.apt') ||
      h == 'sui' ||
      h.endsWith('.sui') ||
      h == 'dnsroot' ||
      h.endsWith('.dnsroot') ||
      h == 'opennic' ||
      h.endsWith('.opennic') ||
      h == 'handshake' ||
      h.endsWith('.handshake') ||
      h == 'root' ||
      h.endsWith('.root') ||
      h == 'cyber' ||
      h.endsWith('.cyber') ||
      // Siklus283: namespace alternatif ipfs/ipns/
      // dweb/hyper/dat/ssb/iroh/pkarr/arweave/ens
      // tak terdelegasi ICANN sama non-globalnya
      // dengan siklus282, suffix persis saja;
      // ipfs.com dan foo.ipfs.example.com tetap
      // publik.
      h == 'ipfs' ||
      h.endsWith('.ipfs') ||
      h == 'ipns' ||
      h.endsWith('.ipns') ||
      h == 'dweb' ||
      h.endsWith('.dweb') ||
      h == 'hyper' ||
      h.endsWith('.hyper') ||
      h == 'dat' ||
      h.endsWith('.dat') ||
      h == 'ssb' ||
      h.endsWith('.ssb') ||
      h == 'iroh' ||
      h.endsWith('.iroh') ||
      h == 'pkarr' ||
      h.endsWith('.pkarr') ||
      h == 'arweave' ||
      h.endsWith('.arweave') ||
      h == 'ens' ||
      h.endsWith('.ens') ||
      // Siklus284: namespace alternatif hype/loki/
      // snode/ygg/gnunet/freenet/zeronet/meshname/
      // alfis/nym tak terdelegasi ICANN sama
      // non-globalnya dengan siklus283, suffix
      // persis saja; x.com dan foo.x.example.com
      // tetap publik.
      h == 'hype' ||
      h.endsWith('.hype') ||
      h == 'loki' ||
      h.endsWith('.loki') ||
      h == 'snode' ||
      h.endsWith('.snode') ||
      h == 'ygg' ||
      h.endsWith('.ygg') ||
      h == 'gnunet' ||
      h.endsWith('.gnunet') ||
      h == 'freenet' ||
      h.endsWith('.freenet') ||
      h == 'zeronet' ||
      h.endsWith('.zeronet') ||
      h == 'meshname' ||
      h.endsWith('.meshname') ||
      h == 'alfis' ||
      h.endsWith('.alfis') ||
      h == 'nym' ||
      h.endsWith('.nym') ||
      // Siklus285: namespace alternatif cjdns/
      // yggdrasil/tox/briar/retroshare/bitmessage/
      // veilid/libp2p/bittorrent/magnet tak
      // terdelegasi ICANN, sama non-globalnya
      // dengan siklus284; suffix persis + bare.
      h == 'cjdns' ||
      h.endsWith('.cjdns') ||
      h == 'yggdrasil' ||
      h.endsWith('.yggdrasil') ||
      h == 'tox' ||
      h.endsWith('.tox') ||
      h == 'briar' ||
      h.endsWith('.briar') ||
      h == 'retroshare' ||
      h.endsWith('.retroshare') ||
      h == 'bitmessage' ||
      h.endsWith('.bitmessage') ||
      h == 'veilid' ||
      h.endsWith('.veilid') ||
      h == 'libp2p' ||
      h.endsWith('.libp2p') ||
      h == 'bittorrent' ||
      h.endsWith('.bittorrent') ||
      h == 'magnet' ||
      h.endsWith('.magnet') ||
      // Siklus286: namespace alternatif kad/
      // ed2k/gnutella/lokinet/oxen/tor/i2pd/
      // web3/dapp/ord tak terdelegasi ICANN,
      // sama non-globalnya dengan siklus285;
      // suffix persis + bare.
      h == 'kad' ||
      h.endsWith('.kad') ||
      h == 'ed2k' ||
      h.endsWith('.ed2k') ||
      h == 'gnutella' ||
      h.endsWith('.gnutella') ||
      h == 'lokinet' ||
      h.endsWith('.lokinet') ||
      h == 'oxen' ||
      h.endsWith('.oxen') ||
      h == 'tor' ||
      h.endsWith('.tor') ||
      h == 'i2pd' ||
      h.endsWith('.i2pd') ||
      h == 'web3' ||
      h.endsWith('.web3') ||
      h == 'dapp' ||
      h.endsWith('.dapp') ||
      h == 'ord' ||
      h.endsWith('.ord') ||
      // Siklus287: namespace alternatif cabal/
      // rad/pear/keet/nostr/scuttlebutt/willow/
      // earthstar/manyverse/patchwork tak
      // terdelegasi ICANN, sama non-globalnya
      // dengan siklus286; suffix persis + bare.
      h == 'cabal' ||
      h.endsWith('.cabal') ||
      h == 'rad' ||
      h.endsWith('.rad') ||
      h == 'pear' ||
      h.endsWith('.pear') ||
      h == 'keet' ||
      h.endsWith('.keet') ||
      h == 'nostr' ||
      h.endsWith('.nostr') ||
      h == 'scuttlebutt' ||
      h.endsWith('.scuttlebutt') ||
      h == 'willow' ||
      h.endsWith('.willow') ||
      h == 'earthstar' ||
      h.endsWith('.earthstar') ||
      h == 'manyverse' ||
      h.endsWith('.manyverse') ||
      h == 'patchwork' ||
      h.endsWith('.patchwork') ||
      // Siklus288: namespace alternatif OpenNIC
      // bbs/chan/cyb/fur/glue/gopher/libre/neo/
      // pirate tak terdelegasi ICANN, sama
      // non-globalnya dengan siklus287; suffix
      // persis + bare.
      h == 'bbs' ||
      h.endsWith('.bbs') ||
      h == 'chan' ||
      h.endsWith('.chan') ||
      h == 'cyb' ||
      h.endsWith('.cyb') ||
      h == 'fur' ||
      h.endsWith('.fur') ||
      h == 'glue' ||
      h.endsWith('.glue') ||
      h == 'gopher' ||
      h.endsWith('.gopher') ||
      h == 'libre' ||
      h.endsWith('.libre') ||
      h == 'neo' ||
      h.endsWith('.neo') ||
      h == 'pirate' ||
      h.endsWith('.pirate') ||
      // Siklus289: namespace ticker naming
      // alternatif xrp/ada/ltc/trx/xlm/icp/fil/
      // hbar/eos tak terdelegasi ICANN, sama
      // non-globalnya dengan siklus288; suffix
      // persis + bare.
      h == 'xrp' ||
      h.endsWith('.xrp') ||
      h == 'ada' ||
      h.endsWith('.ada') ||
      h == 'ltc' ||
      h.endsWith('.ltc') ||
      h == 'trx' ||
      h.endsWith('.trx') ||
      h == 'xlm' ||
      h.endsWith('.xlm') ||
      h == 'icp' ||
      h.endsWith('.icp') ||
      h == 'fil' ||
      h.endsWith('.fil') ||
      h == 'hbar' ||
      h.endsWith('.hbar') ||
      h == 'eos' ||
      h.endsWith('.eos') ||
      h == 'xmr' ||
      h.endsWith('.xmr') ||
      h == 'dash' ||
      h.endsWith('.dash') ||
      h == 'zec' ||
      h.endsWith('.zec') ||
      h == 'avax' ||
      h.endsWith('.avax') ||
      h == 'matic' ||
      h.endsWith('.matic') ||
      h == 'lido' ||
      h.endsWith('.lido') ||
      h == 'crv' ||
      h.endsWith('.crv') ||
      h == 'aave' ||
      h.endsWith('.aave') ||
      h == 'uni' ||
      h.endsWith('.uni') ||
      // Siklus291: namespace ticker naming
      // alternatif inj/sei/tia/kas/rune/ftm/vet/
      // theta/xtz tak terdelegasi ICANN, sama
      // non-globalnya dengan siklus290; suffix
      // persis + bare.
      h == 'inj' ||
      h.endsWith('.inj') ||
      h == 'sei' ||
      h.endsWith('.sei') ||
      h == 'tia' ||
      h.endsWith('.tia') ||
      h == 'kas' ||
      h.endsWith('.kas') ||
      h == 'rune' ||
      h.endsWith('.rune') ||
      h == 'ftm' ||
      h.endsWith('.ftm') ||
      h == 'vet' ||
      h.endsWith('.vet') ||
      h == 'theta' ||
      h.endsWith('.theta') ||
      h == 'xtz' ||
      h.endsWith('.xtz') ||
      // Siklus292: namespace ticker naming
      // alternatif shib/pepe/kava/celo/mina/gala/
      // egld/axs tak terdelegasi ICANN, sama
      // non-globalnya dengan siklus291; suffix
      // persis + bare.
      h == 'shib' ||
      h.endsWith('.shib') ||
      h == 'pepe' ||
      h.endsWith('.pepe') ||
      h == 'kava' ||
      h.endsWith('.kava') ||
      h == 'celo' ||
      h.endsWith('.celo') ||
      h == 'mina' ||
      h.endsWith('.mina') ||
      h == 'gala' ||
      h.endsWith('.gala') ||
      h == 'egld' ||
      h.endsWith('.egld') ||
      h == 'axs' ||
      h.endsWith('.axs') ||
      // Siklus293: namespace ticker naming
      // strk/link/mkr/snx/comp/yfi/sushi/bal tak
      // terdelegasi ICANN sama non-globalnya
      // dengan siklus292, suffix persis saja;
      // strk.com dan foo.strk.example.com tetap
      // publik.
      h == 'strk' ||
      h.endsWith('.strk') ||
      h == 'link' ||
      h.endsWith('.link') ||
      h == 'mkr' ||
      h.endsWith('.mkr') ||
      h == 'snx' ||
      h.endsWith('.snx') ||
      h == 'comp' ||
      h.endsWith('.comp') ||
      h == 'yfi' ||
      h.endsWith('.yfi') ||
      h == 'sushi' ||
      h.endsWith('.sushi') ||
      h == 'bal' ||
      h.endsWith('.bal') ||
      // Siklus294: namespace ticker naming
      // op/etc/wld/ldo/grt/rndr/jup/pyth tak
      // terdelegasi ICANN sama non-globalnya
      // dengan siklus293, suffix persis saja;
      // op.com dan foo.op.example.com tetap
      // publik.
      h == 'op' ||
      h.endsWith('.op') ||
      h == 'etc' ||
      h.endsWith('.etc') ||
      h == 'wld' ||
      h.endsWith('.wld') ||
      h == 'ldo' ||
      h.endsWith('.ldo') ||
      h == 'grt' ||
      h.endsWith('.grt') ||
      h == 'rndr' ||
      h.endsWith('.rndr') ||
      h == 'jup' ||
      h.endsWith('.jup') ||
      h == 'pyth' ||
      h.endsWith('.pyth') ||
      // Siklus295: namespace ticker naming
      // ena/ondo/wif/bonk/floki/btt/pendle/eigen
      // tak terdelegasi ICANN sama non-globalnya
      // dengan siklus294, suffix persis saja;
      // ena.com dan foo.ena.example.com tetap
      // publik.
      h == 'ena' ||
      h.endsWith('.ena') ||
      h == 'ondo' ||
      h.endsWith('.ondo') ||
      h == 'wif' ||
      h.endsWith('.wif') ||
      h == 'bonk' ||
      h.endsWith('.bonk') ||
      h == 'floki' ||
      h.endsWith('.floki') ||
      h == 'btt' ||
      h.endsWith('.btt') ||
      h == 'pendle' ||
      h.endsWith('.pendle') ||
      h == 'eigen' ||
      h.endsWith('.eigen') ||
      // Siklus296: namespace ticker stablecoin
      // usdt/usdc/dai/pyusd/fdusd/tusd/paxg/wbtc
      // tak terdelegasi ICANN sama non-globalnya
      // dengan siklus295, suffix persis saja;
      // usdt.com dan foo.usdt.example.com tetap
      // publik.
      h == 'usdt' ||
      h.endsWith('.usdt') ||
      h == 'usdc' ||
      h.endsWith('.usdc') ||
      h == 'dai' ||
      h.endsWith('.dai') ||
      h == 'pyusd' ||
      h.endsWith('.pyusd') ||
      h == 'fdusd' ||
      h.endsWith('.fdusd') ||
      h == 'tusd' ||
      h.endsWith('.tusd') ||
      h == 'paxg' ||
      h.endsWith('.paxg') ||
      h == 'wbtc' ||
      h.endsWith('.wbtc') ||
      // Siklus297: namespace ticker
      // morpho/spark/ethena/jito/drift/weth/
      // steth/cbeth tak terdelegasi ICANN sama
      // non-globalnya dengan siklus296, suffix
      // persis saja; morpho.com dan
      // foo.morpho.example.com tetap publik.
      h == 'morpho' ||
      h.endsWith('.morpho') ||
      h == 'spark' ||
      h.endsWith('.spark') ||
      h == 'ethena' ||
      h.endsWith('.ethena') ||
      h == 'jito' ||
      h.endsWith('.jito') ||
      h == 'drift' ||
      h.endsWith('.drift') ||
      h == 'weth' ||
      h.endsWith('.weth') ||
      h == 'steth' ||
      h.endsWith('.steth') ||
      h == 'cbeth' ||
      h.endsWith('.cbeth') ||
      // Siklus298: namespace uniswap/defi/
      // farcaster/curve/compound/maker/
      // pancakeswap/raydium tak terdelegasi
      // ICANN sama non-globalnya siklus297,
      // suffix persis saja; uniswap.com dan
      // foo.uniswap.example.com tetap publik.
      h == 'uniswap' ||
      h.endsWith('.uniswap') ||
      h == 'defi' ||
      h.endsWith('.defi') ||
      h == 'farcaster' ||
      h.endsWith('.farcaster') ||
      h == 'curve' ||
      h.endsWith('.curve') ||
      h == 'compound' ||
      h.endsWith('.compound') ||
      h == 'maker' ||
      h.endsWith('.maker') ||
      h == 'pancakeswap' ||
      h.endsWith('.pancakeswap') ||
      h == 'raydium' ||
      h.endsWith('.raydium') ||
      // Siklus299: namespace gmx/dydx/arbitrum/
      // avalanche/cardano/solana/ripple/litecoin
      // tak terdelegasi ICANN sama non-globalnya
      // siklus298, suffix persis saja; gmx.com dan
      // foo.gmx.example.com tetap publik.
      h == 'gmx' ||
      h.endsWith('.gmx') ||
      h == 'dydx' ||
      h.endsWith('.dydx') ||
      h == 'arbitrum' ||
      h.endsWith('.arbitrum') ||
      h == 'avalanche' ||
      h.endsWith('.avalanche') ||
      h == 'cardano' ||
      h.endsWith('.cardano') ||
      h == 'solana' ||
      h.endsWith('.solana') ||
      h == 'ripple' ||
      h.endsWith('.ripple') ||
      h == 'litecoin' ||
      h.endsWith('.litecoin') ||
      // Siklus300: namespace aptos/tron/polkadot/
      // cosmos/algorand/stellar/hedera/filecoin
      // tak terdelegasi ICANN sama non-globalnya
      // siklus299, suffix persis saja; aptos.com dan
      // foo.aptos.example.com tetap publik.
      h == 'aptos' ||
      h.endsWith('.aptos') ||
      h == 'tron' ||
      h.endsWith('.tron') ||
      h == 'polkadot' ||
      h.endsWith('.polkadot') ||
      h == 'cosmos' ||
      h.endsWith('.cosmos') ||
      h == 'algorand' ||
      h.endsWith('.algorand') ||
      h == 'stellar' ||
      h.endsWith('.stellar') ||
      h == 'hedera' ||
      h.endsWith('.hedera') ||
      h == 'filecoin' ||
      h.endsWith('.filecoin') ||
      // Siklus301: namespace ethereum/binance/
      // tether/chainlink/tezos/monero/zcash/
      // dogecoin tak terdelegasi ICANN sama
      // non-globalnya siklus300, suffix persis
      // saja; ethereum.com dan
      // foo.ethereum.example.com tetap publik.
      h == 'ethereum' ||
      h.endsWith('.ethereum') ||
      h == 'binance' ||
      h.endsWith('.binance') ||
      h == 'tether' ||
      h.endsWith('.tether') ||
      h == 'chainlink' ||
      h.endsWith('.chainlink') ||
      h == 'tezos' ||
      h.endsWith('.tezos') ||
      h == 'monero' ||
      h.endsWith('.monero') ||
      h == 'zcash' ||
      h.endsWith('.zcash') ||
      h == 'dogecoin' ||
      h.endsWith('.dogecoin') ||
      // Siklus302: namespace optimism/shibainu/
      // kusama/internetcomputer/injective/toncoin/
      // kaspa/base tak terdelegasi ICANN sama
      // non-globalnya siklus301, suffix persis
      // saja; optimism.com dan
      // foo.optimism.example.com tetap publik.
      h == 'optimism' ||
      h.endsWith('.optimism') ||
      h == 'shibainu' ||
      h.endsWith('.shibainu') ||
      h == 'kusama' ||
      h.endsWith('.kusama') ||
      h == 'internetcomputer' ||
      h.endsWith('.internetcomputer') ||
      h == 'injective' ||
      h.endsWith('.injective') ||
      h == 'toncoin' ||
      h.endsWith('.toncoin') ||
      h == 'kaspa' ||
      h.endsWith('.kaspa') ||
      h == 'base' ||
      h.endsWith('.base') ||
      // Siklus303: namespace flow/vechain/iota/
      // nano/waves/zilliqa/harmony/terra tak
      // terdelegasi ICANN sama non-globalnya
      // siklus302, suffix persis saja; flow.com
      // dan foo.flow.example.com tetap publik.
      h == 'flow' ||
      h.endsWith('.flow') ||
      h == 'vechain' ||
      h.endsWith('.vechain') ||
      h == 'iota' ||
      h.endsWith('.iota') ||
      h == 'nano' ||
      h.endsWith('.nano') ||
      h == 'waves' ||
      h.endsWith('.waves') ||
      h == 'zilliqa' ||
      h.endsWith('.zilliqa') ||
      h == 'harmony' ||
      h.endsWith('.harmony') ||
      h == 'terra' ||
      h.endsWith('.terra') ||
      // Siklus304: namespace shiba/celestia/
      // starknet/zksync/linea/scroll/blast/
      // mantle/taiko tak terdelegasi ICANN sama
      // non-globalnya siklus303, suffix persis
      // saja; shiba.com dan foo.shiba.example.com
      // tetap publik.
      h == 'shiba' ||
      h.endsWith('.shiba') ||
      h == 'celestia' ||
      h.endsWith('.celestia') ||
      h == 'starknet' ||
      h.endsWith('.starknet') ||
      h == 'zksync' ||
      h.endsWith('.zksync') ||
      h == 'linea' ||
      h.endsWith('.linea') ||
      h == 'scroll' ||
      h.endsWith('.scroll') ||
      h == 'blast' ||
      h.endsWith('.blast') ||
      h == 'mantle' ||
      h.endsWith('.mantle') ||
      h == 'taiko' ||
      h.endsWith('.taiko') ||
      // Siklus305: namespace berachain/monad/
      // megaeth/soneium/unichain/corn/mode/zora/
      // fantom tak terdelegasi ICANN sama
      // non-globalnya siklus304, suffix persis
      // saja; berachain.com dan
      // foo.berachain.example.com tetap publik.
      h == 'berachain' ||
      h.endsWith('.berachain') ||
      h == 'monad' ||
      h.endsWith('.monad') ||
      h == 'megaeth' ||
      h.endsWith('.megaeth') ||
      h == 'soneium' ||
      h.endsWith('.soneium') ||
      h == 'unichain' ||
      h.endsWith('.unichain') ||
      h == 'corn' ||
      h.endsWith('.corn') ||
      h == 'mode' ||
      h.endsWith('.mode') ||
      h == 'zora' ||
      h.endsWith('.zora') ||
      h == 'fantom' ||
      h.endsWith('.fantom') ||
      // Siklus306: namespace elrond/multiversx/
      // osmosis/moonbeam/moonriver/astar/acala/
      // bifrost/phala tak terdelegasi ICANN sama
      // non-globalnya siklus305, suffix persis
      // saja; elrond.com dan
      // foo.elrond.example.com tetap publik.
      h == 'elrond' ||
      h.endsWith('.elrond') ||
      h == 'multiversx' ||
      h.endsWith('.multiversx') ||
      h == 'osmosis' ||
      h.endsWith('.osmosis') ||
      h == 'moonbeam' ||
      h.endsWith('.moonbeam') ||
      h == 'moonriver' ||
      h.endsWith('.moonriver') ||
      h == 'astar' ||
      h.endsWith('.astar') ||
      h == 'acala' ||
      h.endsWith('.acala') ||
      h == 'bifrost' ||
      h.endsWith('.bifrost') ||
      h == 'phala' ||
      h.endsWith('.phala') ||
      // Siklus307: namespace neutron/akash/
      // persistence/sentinel/dymension/stride/
      // evmos/juno/axelar tak terdelegasi ICANN
      // sama non-globalnya siklus306, suffix
      // persis saja; neutron.com dan
      // foo.neutron.example.com tetap publik.
      h == 'neutron' ||
      h.endsWith('.neutron') ||
      h == 'akash' ||
      h.endsWith('.akash') ||
      h == 'persistence' ||
      h.endsWith('.persistence') ||
      h == 'sentinel' ||
      h.endsWith('.sentinel') ||
      h == 'dymension' ||
      h.endsWith('.dymension') ||
      h == 'stride' ||
      h.endsWith('.stride') ||
      h == 'evmos' ||
      h.endsWith('.evmos') ||
      h == 'juno' ||
      h.endsWith('.juno') ||
      h == 'axelar' ||
      h.endsWith('.axelar') ||
      // Siklus308: namespace secret/thorchain/
      // maya/zetachain/dfinity/ontology/icon/
      // qtum/manta tak terdelegasi ICANN sama
      // non-globalnya siklus307, suffix persis
      // saja; secret.com dan
      // foo.secret.example.com tetap publik.
      h == 'secret' ||
      h.endsWith('.secret') ||
      h == 'thorchain' ||
      h.endsWith('.thorchain') ||
      h == 'maya' ||
      h.endsWith('.maya') ||
      h == 'zetachain' ||
      h.endsWith('.zetachain') ||
      h == 'dfinity' ||
      h.endsWith('.dfinity') ||
      h == 'ontology' ||
      h.endsWith('.ontology') ||
      h == 'icon' ||
      h.endsWith('.icon') ||
      h == 'qtum' ||
      h.endsWith('.qtum') ||
      h == 'manta' ||
      h.endsWith('.manta') ||
      // Siklus309: namespace namecoin/nmc/dotbit/
      // luna/osmo/akt/scrt/thor/zeta tak terdelegasi
      // ICANN sama non-globalnya siklus308, suffix
      // persis saja; namecoin.com dan
      // foo.namecoin.example.com tetap publik.
      h == 'namecoin' ||
      h.endsWith('.namecoin') ||
      h == 'nmc' ||
      h.endsWith('.nmc') ||
      h == 'dotbit' ||
      h.endsWith('.dotbit') ||
      h == 'luna' ||
      h.endsWith('.luna') ||
      h == 'osmo' ||
      h.endsWith('.osmo') ||
      h == 'akt' ||
      h.endsWith('.akt') ||
      h == 'scrt' ||
      h.endsWith('.scrt') ||
      h == 'thor' ||
      h.endsWith('.thor') ||
      h == 'zeta' ||
      h.endsWith('.zeta') ||
      // Siklus310: namespace cro/ont/lbry/ksm/rose/
      // oasis/miota/xno/grin tak terdelegasi ICANN
      // sama non-globalnya siklus309, suffix persis
      // saja; cro.com dan foo.cro.example.com tetap
      // publik.
      h == 'cro' ||
      h.endsWith('.cro') ||
      h == 'ont' ||
      h.endsWith('.ont') ||
      h == 'lbry' ||
      h.endsWith('.lbry') ||
      h == 'ksm' ||
      h.endsWith('.ksm') ||
      h == 'rose' ||
      h.endsWith('.rose') ||
      h == 'oasis' ||
      h.endsWith('.oasis') ||
      h == 'miota' ||
      h.endsWith('.miota') ||
      h == 'xno' ||
      h.endsWith('.xno') ||
      h == 'grin' ||
      h.endsWith('.grin') ||
      // Siklus311: namespace icx/gas/stratis/ark/lisk/
      // sand/mana/ape/chz tak terdelegasi ICANN sama
      // non-globalnya siklus310, suffix persis saja;
      // icx.com dan foo.icx.example.com tetap publik.
      h == 'icx' ||
      h.endsWith('.icx') ||
      h == 'gas' ||
      h.endsWith('.gas') ||
      h == 'stratis' ||
      h.endsWith('.stratis') ||
      h == 'ark' ||
      h.endsWith('.ark') ||
      h == 'lisk' ||
      h.endsWith('.lisk') ||
      h == 'sand' ||
      h.endsWith('.sand') ||
      h == 'mana' ||
      h.endsWith('.mana') ||
      h == 'ape' ||
      h.endsWith('.ape') ||
      h == 'chz' ||
      h.endsWith('.chz') ||
      // Siklus312: namespace enj/bat/zrx/omg/iost/dcr/
      // pivx/sys/rvn tak terdelegasi ICANN sama
      // non-globalnya siklus311, suffix persis saja;
      // enj.com dan foo.enj.example.com tetap publik.
      h == 'enj' ||
      h.endsWith('.enj') ||
      h == 'bat' ||
      h.endsWith('.bat') ||
      h == 'zrx' ||
      h.endsWith('.zrx') ||
      h == 'omg' ||
      h.endsWith('.omg') ||
      h == 'iost' ||
      h.endsWith('.iost') ||
      h == 'dcr' ||
      h.endsWith('.dcr') ||
      h == 'pivx' ||
      h.endsWith('.pivx') ||
      h == 'sys' ||
      h.endsWith('.sys') ||
      h == 'rvn' ||
      h.endsWith('.rvn') ||
      // Siklus313: namespace xem/nem/hot/iotx/ckb/dgb/
      // zen/ankr/lrc tak terdelegasi ICANN sama
      // non-globalnya siklus312, suffix persis saja;
      // xem.com dan foo.xem.example.com tetap publik.
      h == 'xem' ||
      h.endsWith('.xem') ||
      h == 'nem' ||
      h.endsWith('.nem') ||
      h == 'hot' ||
      h.endsWith('.hot') ||
      h == 'iotx' ||
      h.endsWith('.iotx') ||
      h == 'ckb' ||
      h.endsWith('.ckb') ||
      h == 'dgb' ||
      h.endsWith('.dgb') ||
      h == 'zen' ||
      h.endsWith('.zen') ||
      h == 'ankr' ||
      h.endsWith('.ankr') ||
      h == 'lrc' ||
      h.endsWith('.lrc') ||
      // Siklus314: namespace tfuel/beam/horizen/
      // storj/btg/qnt/fet/render/imx tak
      // terdelegasi ICANN sama non-globalnya
      // siklus313, suffix persis saja; tfuel.com
      // dan foo.tfuel.example.com tetap publik.
      h == 'tfuel' ||
      h.endsWith('.tfuel') ||
      h == 'beam' ||
      h.endsWith('.beam') ||
      h == 'horizen' ||
      h.endsWith('.horizen') ||
      h == 'storj' ||
      h.endsWith('.storj') ||
      h == 'btg' ||
      h.endsWith('.btg') ||
      h == 'qnt' ||
      h.endsWith('.qnt') ||
      h == 'fet' ||
      h.endsWith('.fet') ||
      h == 'render' ||
      h.endsWith('.render') ||
      h == 'imx' ||
      h.endsWith('.imx') ||
      // Siklus315: namespace erg/kda/cfx/wan/celr/
      // skl/ctsi/woo/sxp tak terdelegasi ICANN sama
      // non-globalnya siklus314, suffix persis saja;
      // erg.com dan foo.erg.example.com tetap publik.
      h == 'erg' ||
      h.endsWith('.erg') ||
      h == 'kda' ||
      h.endsWith('.kda') ||
      h == 'cfx' ||
      h.endsWith('.cfx') ||
      h == 'wan' ||
      h.endsWith('.wan') ||
      h == 'celr' ||
      h.endsWith('.celr') ||
      h == 'skl' ||
      h.endsWith('.skl') ||
      h == 'ctsi' ||
      h.endsWith('.ctsi') ||
      h == 'woo' ||
      h.endsWith('.woo') ||
      h == 'sxp' ||
      h.endsWith('.sxp') ||
      // Siklus316: namespace metis/boba/gnosis/
      // cronos/karura/shiden/ronin/xdai/fuse tak
      // terdelegasi ICANN sama non-globalnya
      // siklus315, suffix persis saja; metis.com
      // dan foo.metis.example.com tetap publik.
      h == 'metis' ||
      h.endsWith('.metis') ||
      h == 'boba' ||
      h.endsWith('.boba') ||
      h == 'gnosis' ||
      h.endsWith('.gnosis') ||
      h == 'cronos' ||
      h.endsWith('.cronos') ||
      h == 'karura' ||
      h.endsWith('.karura') ||
      h == 'shiden' ||
      h.endsWith('.shiden') ||
      h == 'ronin' ||
      h.endsWith('.ronin') ||
      h == 'xdai' ||
      h.endsWith('.xdai') ||
      h == 'fuse' ||
      h.endsWith('.fuse') ||
      // Siklus317: namespace aurora/klaytn/iotex/
      // stacks/kaia/wemix/canto/mayachain/fraxtal tak
      // terdelegasi ICANN sama non-globalnya
      // siklus316, suffix persis saja; aurora.com
      // dan foo.aurora.example.com tetap publik.
      h == 'aurora' ||
      h.endsWith('.aurora') ||
      h == 'klaytn' ||
      h.endsWith('.klaytn') ||
      h == 'iotex' ||
      h.endsWith('.iotex') ||
      h == 'stacks' ||
      h.endsWith('.stacks') ||
      h == 'kaia' ||
      h.endsWith('.kaia') ||
      h == 'wemix' ||
      h.endsWith('.wemix') ||
      h == 'canto' ||
      h.endsWith('.canto') ||
      h == 'mayachain' ||
      h.endsWith('.mayachain') ||
      h == 'fraxtal' ||
      h.endsWith('.fraxtal') ||
      // Siklus318: namespace khala/darwinia/heco/
      // okc/kcc/zircuit/morph/sonic/worldchain
      // tak terdelegasi ICANN sama non-globalnya
      // siklus317, suffix persis saja; khala.com
      // dan foo.khala.example.com tetap publik.
      h == 'khala' ||
      h.endsWith('.khala') ||
      h == 'darwinia' ||
      h.endsWith('.darwinia') ||
      h == 'heco' ||
      h.endsWith('.heco') ||
      h == 'okc' ||
      h.endsWith('.okc') ||
      h == 'kcc' ||
      h.endsWith('.kcc') ||
      h == 'zircuit' ||
      h.endsWith('.zircuit') ||
      h == 'morph' ||
      h.endsWith('.morph') ||
      h == 'sonic' ||
      h.endsWith('.sonic') ||
      h == 'worldchain' ||
      h.endsWith('.worldchain') ||
      // Siklus319: namespace opbnb/abstract/helium/
      // band/ocean/axie/sandbox/enjin/chiliz tak
      // terdelegasi ICANN sama non-globalnya
      // siklus318, suffix persis saja; opbnb.com
      // dan foo.opbnb.example.com tetap publik.
      h == 'opbnb' ||
      h.endsWith('.opbnb') ||
      h == 'abstract' ||
      h.endsWith('.abstract') ||
      h == 'helium' ||
      h.endsWith('.helium') ||
      h == 'band' ||
      h.endsWith('.band') ||
      h == 'ocean' ||
      h.endsWith('.ocean') ||
      h == 'axie' ||
      h.endsWith('.axie') ||
      h == 'sandbox' ||
      h.endsWith('.sandbox') ||
      h == 'enjin' ||
      h.endsWith('.enjin') ||
      h == 'chiliz' ||
      h.endsWith('.chiliz') ||
      // Siklus320: namespace immutable/decred/
      // digibyte/ravencoin/everscale/velas/flare/
      // casper/radix tak terdelegasi ICANN sama
      // non-globalnya siklus319, suffix persis
      // saja; immutable.com dan
      // foo.immutable.example.com tetap publik.
      h == 'immutable' ||
      h.endsWith('.immutable') ||
      h == 'decred' ||
      h.endsWith('.decred') ||
      h == 'digibyte' ||
      h.endsWith('.digibyte') ||
      h == 'ravencoin' ||
      h.endsWith('.ravencoin') ||
      h == 'everscale' ||
      h.endsWith('.everscale') ||
      h == 'velas' ||
      h.endsWith('.velas') ||
      h == 'flare' ||
      h.endsWith('.flare') ||
      h == 'casper' ||
      h.endsWith('.casper') ||
      h == 'radix' ||
      h.endsWith('.radix') ||
      // Siklus321: namespace stark/swarm/bzz/
      // session/haven/zano/dero/banano/
      // constellation tak terdelegasi ICANN sama
      // non-globalnya siklus320, suffix persis
      // saja; stark.com dan
      // foo.stark.example.com tetap publik.
      h == 'stark' ||
      h.endsWith('.stark') ||
      h == 'swarm' ||
      h.endsWith('.swarm') ||
      h == 'bzz' ||
      h.endsWith('.bzz') ||
      h == 'session' ||
      h.endsWith('.session') ||
      h == 'haven' ||
      h.endsWith('.haven') ||
      h == 'zano' ||
      h.endsWith('.zano') ||
      h == 'dero' ||
      h.endsWith('.dero') ||
      h == 'banano' ||
      h.endsWith('.banano') ||
      h == 'constellation' ||
      h.endsWith('.constellation') ||
      // Siklus322: namespace gemini/spartan/nex/
      // matrix/xmpp/bluesky/atproto/mastodon/
      // fediverse tak terdelegasi ICANN sama
      // non-globalnya siklus321, suffix persis
      // saja; gemini.com dan
      // foo.gemini.example.com tetap publik.
      h == 'gemini' ||
      h.endsWith('.gemini') ||
      h == 'spartan' ||
      h.endsWith('.spartan') ||
      h == 'nex' ||
      h.endsWith('.nex') ||
      h == 'matrix' ||
      h.endsWith('.matrix') ||
      h == 'xmpp' ||
      h.endsWith('.xmpp') ||
      h == 'bluesky' ||
      h.endsWith('.bluesky') ||
      h == 'atproto' ||
      h.endsWith('.atproto') ||
      h == 'mastodon' ||
      h.endsWith('.mastodon') ||
      h == 'fediverse' ||
      h.endsWith('.fediverse') ||
      // Siklus323: namespace hypercore/holesail/
      // autobase/hyperdrive/hyperbee/corestore/
      // dht/torrent/kazaa tak terdelegasi ICANN
      // sama non-globalnya siklus322, suffix
      // persis saja; hypercore.com dan
      // foo.hypercore.example.com tetap publik.
      h == 'hypercore' ||
      h.endsWith('.hypercore') ||
      h == 'holesail' ||
      h.endsWith('.holesail') ||
      h == 'autobase' ||
      h.endsWith('.autobase') ||
      h == 'hyperdrive' ||
      h.endsWith('.hyperdrive') ||
      h == 'hyperbee' ||
      h.endsWith('.hyperbee') ||
      h == 'corestore' ||
      h.endsWith('.corestore') ||
      h == 'dht' ||
      h.endsWith('.dht') ||
      h == 'torrent' ||
      h.endsWith('.torrent') ||
      h == 'kazaa' ||
      h.endsWith('.kazaa') ||
      // Siklus324: namespace limewire/soulseek/
      // dcplusplus/emule/bearshare/morpheus/
      // ares/winmx/shareaza tak terdelegasi ICANN
      // sama non-globalnya siklus323, suffix
      // persis saja; limewire.com dan
      // foo.limewire.example.com tetap publik.
      h == 'limewire' ||
      h.endsWith('.limewire') ||
      h == 'soulseek' ||
      h.endsWith('.soulseek') ||
      h == 'dcplusplus' ||
      h.endsWith('.dcplusplus') ||
      h == 'emule' ||
      h.endsWith('.emule') ||
      h == 'bearshare' ||
      h.endsWith('.bearshare') ||
      h == 'morpheus' ||
      h.endsWith('.morpheus') ||
      h == 'ares' ||
      h.endsWith('.ares') ||
      h == 'winmx' ||
      h.endsWith('.winmx') ||
      h == 'shareaza' ||
      h.endsWith('.shareaza') ||
      // Siklus325: namespace frostwire/napster/
      // grokster/imesh/audiogalaxy/filetopia/
      // gnucleus/piolet/overnet/fasttrack/openft
      // tak terdelegasi ICANN sama non-globalnya
      // siklus324, suffix persis saja;
      // frostwire.com dan
      // foo.frostwire.example.com tetap publik.
      h == 'frostwire' ||
      h.endsWith('.frostwire') ||
      h == 'napster' ||
      h.endsWith('.napster') ||
      h == 'grokster' ||
      h.endsWith('.grokster') ||
      h == 'imesh' ||
      h.endsWith('.imesh') ||
      h == 'audiogalaxy' ||
      h.endsWith('.audiogalaxy') ||
      h == 'filetopia' ||
      h.endsWith('.filetopia') ||
      h == 'gnucleus' ||
      h.endsWith('.gnucleus') ||
      h == 'piolet' ||
      h.endsWith('.piolet') ||
      h == 'overnet' ||
      h.endsWith('.overnet') ||
      h == 'fasttrack' ||
      h.endsWith('.fasttrack') ||
      h == 'openft' ||
      h.endsWith('.openft') ||
      // Siklus326: namespace mute/waste/exosee/
      // winny/edonkey/opennap/directconnect/
      // bitzi/mp2p/hydranode/tribler tak
      // terdelegasi ICANN sama non-globalnya
      // siklus325, suffix persis saja;
      // mute.com dan foo.mute.example.com
      // tetap publik.
      h == 'mute' ||
      h.endsWith('.mute') ||
      h == 'waste' ||
      h.endsWith('.waste') ||
      h == 'exosee' ||
      h.endsWith('.exosee') ||
      h == 'winny' ||
      h.endsWith('.winny') ||
      h == 'edonkey' ||
      h.endsWith('.edonkey') ||
      h == 'opennap' ||
      h.endsWith('.opennap') ||
      h == 'directconnect' ||
      h.endsWith('.directconnect') ||
      h == 'bitzi' ||
      h.endsWith('.bitzi') ||
      h == 'mp2p' ||
      h.endsWith('.mp2p') ||
      h == 'hydranode' ||
      h.endsWith('.hydranode') ||
      h == 'tribler' ||
      h.endsWith('.tribler') ||
      // Siklus327: namespace oz/sns/emercoin/
      // peercoin/groestl/vertcoin/osmos/
      // reticulum/simplex/activitypub/mirror tak
      // terdelegasi ICANN sama non-globalnya
      // siklus326, suffix persis saja;
      // oz.com dan foo.oz.example.com
      // tetap publik.
      h == 'oz' ||
      h.endsWith('.oz') ||
      h == 'sns' ||
      h.endsWith('.sns') ||
      h == 'emercoin' ||
      h.endsWith('.emercoin') ||
      h == 'peercoin' ||
      h.endsWith('.peercoin') ||
      h == 'groestl' ||
      h.endsWith('.groestl') ||
      h == 'vertcoin' ||
      h.endsWith('.vertcoin') ||
      h == 'osmos' ||
      h.endsWith('.osmos') ||
      h == 'reticulum' ||
      h.endsWith('.reticulum') ||
      h == 'simplex' ||
      h.endsWith('.simplex') ||
      h == 'activitypub' ||
      h.endsWith('.activitypub') ||
      h == 'mirror' ||
      h.endsWith('.mirror') ||
      // Siklus328: namespace alternatif te/rm/hi/
      // kresus/pudgy/anime/manga/witg/pog/dream/
      // binanceus tak terdelegasi ICANN sama
      // non-globalnya dengan siklus327, suffix
      // persis saja; x.com dan
      // foo.x.example.com tetap publik.
      h == 'te' ||
      h.endsWith('.te') ||
      h == 'rm' ||
      h.endsWith('.rm') ||
      h == 'hi' ||
      h.endsWith('.hi') ||
      h == 'kresus' ||
      h.endsWith('.kresus') ||
      h == 'pudgy' ||
      h.endsWith('.pudgy') ||
      h == 'anime' ||
      h.endsWith('.anime') ||
      h == 'manga' ||
      h.endsWith('.manga') ||
      h == 'witg' ||
      h.endsWith('.witg') ||
      h == 'pog' ||
      h.endsWith('.pog') ||
      h == 'dream' ||
      h.endsWith('.dream') ||
      h == 'binanceus' ||
      h.endsWith('.binanceus') ||
      // Siklus329: namespace alternatif radicle/
      // holepunch/localnet/dns/priv/intra/katana/
      // plume/hyperliquid/hyperevm/eclipse tak
      // terdelegasi ICANN sama non-globalnya
      // dengan siklus328, suffix persis saja;
      // x.com dan foo.x.example.com tetap publik.
      h == 'radicle' ||
      h.endsWith('.radicle') ||
      h == 'holepunch' ||
      h.endsWith('.holepunch') ||
      h == 'localnet' ||
      h.endsWith('.localnet') ||
      h == 'dns' ||
      h.endsWith('.dns') ||
      h == 'priv' ||
      h.endsWith('.priv') ||
      h == 'intra' ||
      h.endsWith('.intra') ||
      h == 'katana' ||
      h.endsWith('.katana') ||
      h == 'plume' ||
      h.endsWith('.plume') ||
      h == 'hyperliquid' ||
      h.endsWith('.hyperliquid') ||
      h == 'hyperevm' ||
      h.endsWith('.hyperevm') ||
      h == 'eclipse' ||
      h.endsWith('.eclipse') ||
      // Siklus330: namespace alternatif klever/ln/
      // npub/cashu/freename/peername/bns/bera/
      // degen/move/yeti tak terdelegasi ICANN sama
      // non-globalnya dengan siklus329, suffix
      // persis saja; x.com dan foo.x.example.com
      // tetap publik.
      h == 'klever' ||
      h.endsWith('.klever') ||
      h == 'ln' ||
      h.endsWith('.ln') ||
      h == 'npub' ||
      h.endsWith('.npub') ||
      h == 'cashu' ||
      h.endsWith('.cashu') ||
      h == 'freename' ||
      h.endsWith('.freename') ||
      h == 'peername' ||
      h.endsWith('.peername') ||
      h == 'bns' ||
      h.endsWith('.bns') ||
      h == 'bera' ||
      h.endsWith('.bera') ||
      h == 'degen' ||
      h.endsWith('.degen') ||
      h == 'move' ||
      h.endsWith('.move') ||
      h == 'yeti' ||
      h.endsWith('.yeti') ||
      // Siklus331: namespace alternatif aero/brett/
      // popcat/turbo/neiro/mog/fartcoin/goat/
      // virtual/pnut/moodeng tak terdelegasi ICANN
      // sama non-globalnya dengan siklus330, suffix
      // persis saja; x.com dan foo.x.example.com
      // tetap publik.
      h == 'aero' ||
      h.endsWith('.aero') ||
      h == 'brett' ||
      h.endsWith('.brett') ||
      h == 'popcat' ||
      h.endsWith('.popcat') ||
      h == 'turbo' ||
      h.endsWith('.turbo') ||
      h == 'neiro' ||
      h.endsWith('.neiro') ||
      h == 'mog' ||
      h.endsWith('.mog') ||
      h == 'fartcoin' ||
      h.endsWith('.fartcoin') ||
      h == 'goat' ||
      h.endsWith('.goat') ||
      h == 'virtual' ||
      h.endsWith('.virtual') ||
      h == 'pnut' ||
      h.endsWith('.pnut') ||
      h == 'moodeng' ||
      h.endsWith('.moodeng') ||
      // Siklus332: namespace alternatif spx/
      // gigachad/sigma/wojak/apu/andy/bobo/
      // kekius/maximus/neirocto/chad tak
      // terdelegasi ICANN sama non-globalnya
      // dengan siklus331, suffix persis saja;
      // x.com dan foo.x.example.com tetap
      // publik.
      h == 'spx' ||
      h.endsWith('.spx') ||
      h == 'gigachad' ||
      h.endsWith('.gigachad') ||
      h == 'sigma' ||
      h.endsWith('.sigma') ||
      h == 'wojak' ||
      h.endsWith('.wojak') ||
      h == 'apu' ||
      h.endsWith('.apu') ||
      h == 'andy' ||
      h.endsWith('.andy') ||
      h == 'bobo' ||
      h.endsWith('.bobo') ||
      h == 'kekius' ||
      h.endsWith('.kekius') ||
      h == 'maximus' ||
      h.endsWith('.maximus') ||
      h == 'neirocto' ||
      h.endsWith('.neirocto') ||
      h == 'chad' ||
      h.endsWith('.chad') ||
      // Siklus333: namespace fediverse lemmy/
      // misskey/pleroma/akkoma/pixelfed/peertube/
      // funkwhale/gotosocial/bookwyrm/friendica/
      // hubzilla/diaspora tak terdelegasi ICANN
      // sama non-globalnya dengan siklus332,
      // suffix persis saja; x.com dan
      // foo.x.example.com tetap publik.
      h == 'lemmy' ||
      h.endsWith('.lemmy') ||
      h == 'misskey' ||
      h.endsWith('.misskey') ||
      h == 'pleroma' ||
      h.endsWith('.pleroma') ||
      h == 'akkoma' ||
      h.endsWith('.akkoma') ||
      h == 'pixelfed' ||
      h.endsWith('.pixelfed') ||
      h == 'peertube' ||
      h.endsWith('.peertube') ||
      h == 'funkwhale' ||
      h.endsWith('.funkwhale') ||
      h == 'gotosocial' ||
      h.endsWith('.gotosocial') ||
      h == 'bookwyrm' ||
      h.endsWith('.bookwyrm') ||
      h == 'friendica' ||
      h.endsWith('.friendica') ||
      h == 'hubzilla' ||
      h.endsWith('.hubzilla') ||
      h == 'diaspora' ||
      h.endsWith('.diaspora') ||
      // Siklus334: namespace fediverse bsky/
      // snac/firefish/sharkey/calckey/iceshrimp/
      // mitra/rebased/soapbox/hometown/glitch/
      // kbin tak terdelegasi ICANN sama
      // non-globalnya dengan siklus333,
      // suffix persis saja; x.com dan
      // foo.x.example.com tetap publik.
      h == 'bsky' ||
      h.endsWith('.bsky') ||
      h == 'snac' ||
      h.endsWith('.snac') ||
      h == 'firefish' ||
      h.endsWith('.firefish') ||
      h == 'sharkey' ||
      h.endsWith('.sharkey') ||
      h == 'calckey' ||
      h.endsWith('.calckey') ||
      h == 'iceshrimp' ||
      h.endsWith('.iceshrimp') ||
      h == 'mitra' ||
      h.endsWith('.mitra') ||
      h == 'rebased' ||
      h.endsWith('.rebased') ||
      h == 'soapbox' ||
      h.endsWith('.soapbox') ||
      h == 'hometown' ||
      h.endsWith('.hometown') ||
      h == 'glitch' ||
      h.endsWith('.glitch') ||
      h == 'kbin' ||
      h.endsWith('.kbin') ||
      // Siklus335: namespace fediverse
      // writefreely/mobilizon/owncast/bonfire/
      // streams/epicyon/pumpio/statusnet/
      // postactiv/catodon/fedibird/loops tak
      // terdelegasi ICANN sama non-globalnya
      // dengan siklus334, suffix persis saja;
      // x.com dan foo.x.example.com tetap
      // publik.
      h == 'writefreely' ||
      h.endsWith('.writefreely') ||
      h == 'mobilizon' ||
      h.endsWith('.mobilizon') ||
      h == 'owncast' ||
      h.endsWith('.owncast') ||
      h == 'bonfire' ||
      h.endsWith('.bonfire') ||
      h == 'streams' ||
      h.endsWith('.streams') ||
      h == 'epicyon' ||
      h.endsWith('.epicyon') ||
      h == 'pumpio' ||
      h.endsWith('.pumpio') ||
      h == 'statusnet' ||
      h.endsWith('.statusnet') ||
      h == 'postactiv' ||
      h.endsWith('.postactiv') ||
      h == 'catodon' ||
      h.endsWith('.catodon') ||
      h == 'fedibird' ||
      h.endsWith('.fedibird') ||
      h == 'loops' ||
      h.endsWith('.loops') ||
      // Siklus336: namespace protokol
      // finger/dict/nntp/irc/whois/ldap/
      // telnet/ssh/ftp/sftp/smb/sip tak
      // terdelegasi ICANN sama non-globalnya
      // dengan siklus335, suffix persis saja;
      // x.com dan foo.x.example.com tetap
      // publik.
      h == 'finger' ||
      h.endsWith('.finger') ||
      h == 'dict' ||
      h.endsWith('.dict') ||
      h == 'nntp' ||
      h.endsWith('.nntp') ||
      h == 'irc' ||
      h.endsWith('.irc') ||
      h == 'whois' ||
      h.endsWith('.whois') ||
      h == 'ldap' ||
      h.endsWith('.ldap') ||
      h == 'telnet' ||
      h.endsWith('.telnet') ||
      h == 'ssh' ||
      h.endsWith('.ssh') ||
      h == 'ftp' ||
      h.endsWith('.ftp') ||
      h == 'sftp' ||
      h.endsWith('.sftp') ||
      h == 'smb' ||
      h.endsWith('.smb') ||
      h == 'sip' ||
      h.endsWith('.sip')  ) {

    return true;
  }
  final v4 = _parseInetAton(h) ?? _embeddedV4(h);
  if (v4 != null) {
    final a = v4 >> 24;
    final b = (v4 >> 16) & 0xff;
    final c = (v4 >> 8) & 0xff;
    final d = v4 & 0xff;
    // Siklus267: tertanam publik tidak boleh
    // melewati penilaian v6 khusus prefixnya
    // (mis. ISATAP di bawah prefix khusus).
    return _isPrivateV6(h) ||
        a == 10 ||
        a == 127 ||
        a == 0 ||
        (a == 172 && b >= 16 && b <= 31) ||
        (a == 192 && b == 168) ||
        (a == 169 && b == 254) ||
        // Siklus247: 100.64/10 shared address space
        // (RFC 6598) non-global, bukan host publik.
        (a == 100 && b >= 64 && b <= 127) ||
        // Siklus248: benchmarking 198.18/15 (RFC 2544),
        // dokumentasi TEST-NET (RFC 5737), dan reserved
        // 240/4 termasuk broadcast (RFC 1112) non-global.
        (a == 198 && (b == 18 || b == 19)) ||
        (a == 192 && b == 0 && c == 2) ||
        (a == 198 && b == 51 && c == 100) ||
        (a == 203 && b == 0 && c == 113) ||
        a >= 240 ||
        // Siklus249: multicast 224/4 (RFC 1112, bukan host
        // unicast) dan 192.0.0.0/24 special-purpose IANA
        // non-global, kecuali anycast global .9/.10.
        (a >= 224 && a <= 239) ||
        (a == 192 && b == 0 && c == 0 && d != 9 && d != 10) ||
        // Siklus254: 192.88.99.0/24 deprecated 6to4
        // relay anycast (RFC 7526) non-global.
        (a == 192 && b == 88 && c == 99) ||
        // Siklus263: 192.175.48.0/24 Direct Delegation
        // AS112 (IANA special-purpose anycast DNS)
        // bukan host global, refuse persis /24.
        (a == 192 && b == 175 && c == 48) ||
        // Siklus264: AS112-v4 192.31.196.0/24 + AMT
        // 192.52.193.0/24 (IANA special-purpose
        // anycast/relay) bukan host global, /24 persis.
        (a == 192 && b == 31 && c == 196) ||
        (a == 192 && b == 52 && c == 193);
  }
  return _isPrivateV6(h);
}

/// Siklus244: IPv6 privat dinilai dari hextet, bukan awalan
/// teks - startsWith fc/fd menolak hostname publik
/// (fdroid.org), sedangkan ULA/link-local di luar fe80:
/// (fd00::1, fe90::1) lolos. Hanya host ber-':' yang
/// dinilai: loopback ::1 (bentuk panjang juga),
/// unspecified ::, ULA fc00::/7, link-local fe80::/10.
bool _isPrivateV6(String h) {
  if (!h.contains(':')) return false;
  final groups = h.split(':');
  final first = groups.first.isEmpty ? 0 : int.tryParse(groups.first, radix: 16);
  if (first == null) return false;
  if ((first & 0xfe00) == 0xfc00) return true;
  if ((first & 0xffc0) == 0xfe80) return true;
  // Siklus247: fec0::/10 site-local deprecated
  // (RFC 3879) non-global, bukan host publik.
  if ((first & 0xffc0) == 0xfec0) return true;
  // Siklus249: multicast ff00::/8 (RFC 4291) bukan host
  // unicast publik.
  if ((first & 0xff00) == 0xff00) return true;
  // Siklus251: SRv6 SID 5f00::/16 (RFC 9603) bukan host
  // global; batas 5f01::/5eff:: tetap deliver.
  if (first == 0x5f00) return true;
  // Siklus248: 2001:db8::/32 dokumentasi (RFC 3849)
  // non-global, bukan host publik.
  if (first == 0x2001 && groups.length > 1) {
    final second =
        groups[1].isEmpty ? null : int.tryParse(groups[1], radix: 16);
    if (second == 0x0db8) return true;
  }
  // Siklus250: rentang khusus v6 non-global - discard
  // 100::/64 (RFC 6666), benchmarking 2001:2::/48
  // (RFC 5180), ORCHIDv2 2001:20::/28 (RFC 7343);
  // dinilai dari hextet ter-expand, batas publik
  // di luar rentang persis tetap deliver.
  final expanded = _expandV6(h);
  if (expanded != null &&
      // Siklus252: Teredo 2001::/32 (RFC 4380 tunnel,
      // bukan host global) refuse persis; ORCHID lama
      // 2001:10::/28 tidak diambil (pin250 deliver).
      // Siklus255: AMT 2001:3::/32 (RFC 7450 relay
      // anycast) bukan host global, refuse persis /32;
      // ORCHID lama 2001:10::/28 tetap apa adanya.
      // Siklus256: LISP EID 2001:5::/32 (RFC 7955
      // endpoint identifier) bukan host global,
      // refuse persis /32.
      // Siklus260: AS112-v6 2001:4:112::/48 (IANA
      // special-purpose non-global) refuse persis /48;
      // 2001:4::1 batas publik tetap deliver.
      ((expanded[0] == 0x2001 &&
              expanded[1] == 4 &&
              expanded[2] == 0x0112) ||
          (expanded[0] == 0x2001 && expanded[1] == 5) ||
          (expanded[0] == 0x2001 && expanded[1] == 3) ||
          (expanded[0] == 0x2001 && expanded[1] == 0) ||
          (expanded[0] == 0x0100 &&
              expanded[1] == 0 &&
              expanded[2] == 0 &&
              expanded[3] == 0) ||
          (expanded[0] == 0x2001 &&
              expanded[1] == 0x0002 &&
              expanded[2] == 0) ||
          (expanded[0] == 0x2001 &&
              (expanded[1] & 0xfff0) == 0x0020) ||
          // Siklus253: dokumentasi 3fff::/20 (RFC 9637)
          // bukan host global, refuse persis /20.
          (expanded[0] == 0x3fff && (expanded[1] & 0xf000) == 0) ||
          // Siklus263: 2620:4f:8000::/48 Direct
          // Delegation AS112 (IANA special-purpose
          // anycast DNS) bukan host global, /48 persis.
          // Siklus265: PCP anycast 2001:1::1/128
          // (RFC 7723) + TURN anycast 2001:1::2/128
          // (RFC 8155) IANA special-purpose bukan
          // host global biasa, refuse persis /128;
          // batas 2001:1::3 tetap deliver.
          (expanded[0] == 0x2001 &&
              expanded[1] == 1 &&
              expanded[2] == 0 &&
              expanded[3] == 0 &&
              expanded[4] == 0 &&
              expanded[5] == 0 &&
              expanded[6] == 0 &&
              (expanded[7] == 1 || expanded[7] == 2)) ||
          // Siklus266: 64:ff9b:1::/48 local-use NAT64
          // (RFC 8215, IANA special-purpose globally-
          // reachable False) bukan host global biasa
          // walau tertanam publik, refuse persis /48;
          // well-known 64:ff9b::/96 tetap dinilai dari
          // tertanamnya.
          (expanded[0] == 0x0064 &&
              expanded[1] == 0xff9b &&
              expanded[2] == 1) ||
          (expanded[0] == 0x2620 &&
              expanded[1] == 0x004f &&
              expanded[2] == 0x8000))) {
    return true;
  }
  final values = [
    for (final g in groups) g.isEmpty ? 0 : int.tryParse(g, radix: 16),
  ];
  if (values.any((v) => v == null)) return false;
  final nums = values.cast<int>();
  return nums.every((v) => v == 0) ||
      (nums.last == 1 && nums.take(nums.length - 1).every((v) => v == 0));
}

/// Parse bentuk IPv4 inet_aton: 1-4 bagian desimal/oktal (awalan 0)/
/// heksadesimal (awalan 0x), bagian terakhir mengisi byte sisa.
/// Null bila bukan bentuk numerik sah (hostname biasa).
int? _parseInetAton(String h) {
  final parts = h.split('.');
  if (parts.isEmpty || parts.length > 4) return null;
  final values = <int>[];
  for (final part in parts) {
    if (part.isEmpty) return null;
    int? value;
    if (part.startsWith('0x')) {
      value = int.tryParse(part.substring(2), radix: 16);
    } else if (part.length > 1 && part.startsWith('0')) {
      value = int.tryParse(part, radix: 8);
    } else {
      value = int.tryParse(part);
    }
    if (value == null || value < 0) return null;
    values.add(value);
  }
  for (var i = 0; i < values.length - 1; i++) {
    if (values[i] > 255) return null;
  }
  final lastBits = 8 * (5 - values.length);
  if (values.last >= (1 << lastBits)) return null;
  var addr = values.last;
  for (var i = 0; i < values.length - 1; i++) {
    addr += values[i] << (24 - 8 * i);
  }
  return addr;
}

/// Siklus245: IPv4 tertanam di IPv6 dinilai dari alamat
/// dalamnya - mapped ::ffff:a.b.c.d (termasuk varian
/// 0::ffff:xxxx:xxxx), kompatibel ::a.b.c.d / ::xxxx:xxxx,
/// dan NAT64 64:ff9b::/96 + 64:ff9b:1::/48. Rentang
/// privat v4 sendiri tidak diperluas.
int? _embeddedV4(String h) {
  final groups = _expandV6(h);
  if (groups == null) return null;
  bool zeros(int from, int to) =>
      groups.sublist(from, to).every((g) => g == 0);
  final embedded = (groups[6] << 16) + groups[7];
  if (zeros(0, 5) && groups[5] == 0xffff) return embedded;
  if (zeros(0, 6)) return embedded;
  // Siklus266: 64:ff9b:1::/48 local-use tidak dinilai
  // dari tertanamnya di sini; _isPrivateV6 refuse
  // persis /48. Well-known 64:ff9b::/96 tetap.
  if (groups[0] == 0x64 &&
      groups[1] == 0xff9b &&
      groups[2] == 0 &&
      zeros(3, 6)) {
    return embedded;
  }
  // Siklus267: ISATAP RFC5214 IID 0000:5efe:<v4> /
  // 0200:5efe:<v4> dinilai dari tertanamnya sama
  // seperti mapped/NAT64/6to4; tertanam publik
  // tetap deliver di prefix global.
  if ((groups[4] == 0 || groups[4] == 0x0200) &&
      groups[5] == 0x5efe) {
    return embedded;
  }
  // Siklus251: 6to4 2002::/16 (RFC 3056) dinilai dari
  // IPv4 tertanam di hextet 1-2, sama seperti NAT64;
  // tertanam publik tetap deliver.
  if (groups[0] == 0x2002) {
    return (groups[1] << 16) + groups[2];
  }
  return null;
}

/// Expand IPv6 (kompresi :: + ekor IPv4 dotted) jadi
/// 8 hextet, atau null bila bentuknya tidak sah.
List<int>? _expandV6(String h) {
  if (!h.contains(':')) return null;
  var text = h;
  final zone = text.indexOf('%');
  if (zone >= 0) text = text.substring(0, zone);
  final halves = text.split('::');
  if (halves.length > 2) return null;
  List<int>? parseSide(String side) {
    if (side.isEmpty) return const [];
    final out = <int>[];
    final parts = side.split(':');
    for (var i = 0; i < parts.length; i++) {
      final part = parts[i];
      if (part.contains('.')) {
        if (i != parts.length - 1) return null;
        final v4 = _parseInetAton(part);
        if (v4 == null) return null;
        out.add(v4 >> 16);
        out.add(v4 & 0xffff);
      } else {
        final value = int.tryParse(part, radix: 16);
        if (value == null || value < 0 || value > 0xffff) return null;
        out.add(value);
      }
    }
    return out;
  }

  final head = parseSide(halves[0]);
  if (head == null) return null;
  if (halves.length == 1) return head.length == 8 ? head : null;
  final tail = parseSide(halves[1]);
  if (tail == null || head.length + tail.length > 7) return null;
  return [
    ...head,
    ...List<int>.filled(8 - head.length - tail.length, 0),
    ...tail,
  ];
}

/// Decide one shared item under [adoption]. Pure and total: every
/// input yields exactly one decision, refusal carries no content.
IosShareDecision decideIosShare({
  required IosShareTargetAdoption adoption,
  required IosSharePayload payload,
  required IosShareContext context,
}) {
  final blocked = adoption.adoptionRefusal;
  if (blocked != null) {
    return IosShareDecision(
      IosShareTargetAction.keepNativeExtension,
      blocked,
    );
  }
  IosShareDecision refuse(IosShareTargetRefusal r) =>
      IosShareDecision(IosShareTargetAction.refuse, r);
  if (payload.consumed) {
    return refuse(IosShareTargetRefusal.alreadyConsumed);
  }
  if (payload.extensionFetchedNetwork) {
    return refuse(IosShareTargetRefusal.networkInExtension);
  }
  if (payload.attachment != IosShareAttachment.text &&
      payload.attachment != IosShareAttachment.url) {
    return refuse(IosShareTargetRefusal.unsupportedAttachment);
  }
  final text = payload.text?.trim() ?? '';
  if (text.isEmpty || text.contains('\u0000')) {
    return refuse(IosShareTargetRefusal.malformed);
  }
  if (text.length > IosSharePayload.maxTextLength) {
    return refuse(IosShareTargetRefusal.oversize);
  }
  if (!context.identityLoaded) {
    return const IosShareDecision(
      IosShareTargetAction.parkInMemory,
      IosShareTargetRefusal.identityNotLoaded,
    );
  }
  if (context.incognito) return refuse(IosShareTargetRefusal.incognito);
  if (context.optedOut) return refuse(IosShareTargetRefusal.optedOut);
  final uri = Uri.tryParse(text);
  if (uri != null && (uri.scheme == 'http' || uri.scheme == 'https')) {
    if (text.length > IosSharePayload.maxUrlLength) {
      return refuse(IosShareTargetRefusal.oversize);
    }
    if (uri.userInfo.isNotEmpty) {
      return refuse(IosShareTargetRefusal.credentialUrl);
    }
    if (uri.host.isEmpty) return refuse(IosShareTargetRefusal.malformed);
    if (_isPrivateHost(uri.host)) {
      return refuse(IosShareTargetRefusal.privateHostUrl);
    }
    return const IosShareDecision(IosShareTargetAction.deliverUrl);
  }
  if (payload.attachment == IosShareAttachment.url) {
    return refuse(IosShareTargetRefusal.malformed);
  }
  if (uri != null && uri.hasScheme && uri.scheme != 'hutatsu') {
    return refuse(IosShareTargetRefusal.malformed);
  }
  return const IosShareDecision(IosShareTargetAction.deliverText);
}
