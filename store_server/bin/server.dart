import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:mcp_server/mcp_server.dart';
import 'package:store_server/screens.dart';
import 'package:store_server/terminal_link.dart';

/// store_server — one server, three screens, one terminal.
///
///   terminal_sim (C) ──stdio/serial──▶ THIS server ──MCP──▶ tablet  (ui://kiosk)
///                                                   ──MCP──▶ PC      (ui://pos)
///                                                   ──MCP──▶ kitchen (ui://kds)
///
/// The server owns the store's state — the order queue and the day's takings.
/// It does not own payment: an approval request is handed to the terminal and
/// the answer is handed back, and that is the entire relationship.
/// Trace file — a host that spawns this server over stdio swallows stderr, so
/// "which document did the player actually ask for" has to be written down.
void _trace(String line) {
  final f = Platform.environment['STORE_SERVER_TRACE'];
  if (f == null) return;
  File(f).writeAsStringSync(
    '${DateTime.now().toIso8601String()}  $line\n',
    mode: FileMode.append,
  );
}

/// The shop's pictures, served over HTTP beside the MCP link.
///
/// The screens could carry the bytes themselves — a `data:` URI in the tool
/// result renders fine. But then every state snapshot carries them: 126,765
/// characters crossing the wire, parsed and re-resolved on each rebuild, for
/// pictures that never change. A URL is forty characters, and the client's
/// image cache keys on it, so the bytes travel once.
///
/// stdio stays the MCP channel; this is only for bytes.
Future<int> _serveMenuImages(String bundleRoot) async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  server.listen((req) async {
    final name = req.uri.pathSegments.isEmpty ? '' : req.uri.pathSegments.last;
    final f = File('$bundleRoot/assets/menu/$name');
    if (!name.contains('..') && f.existsSync()) {
      req.response.headers.contentType = ContentType('image', 'jpeg');
      // The pictures are immutable for the life of the bundle.
      req.response.headers.set('cache-control', 'public, max-age=31536000');
      await req.response.addStream(f.openRead());
    } else {
      req.response.statusCode = HttpStatus.notFound;
    }
    await req.response.close();
  });
  return server.port;
}

void main(List<String> args) async {
  final terminal = TerminalLink();
  // Resolved against this file, not the working directory. A host that
  // connects over stdio — AppPlayer, Claude Desktop — spawns the server from
  // wherever it happens to be, and a relative path would send it looking for
  // the terminal in the host's own directory.
  final here = File.fromUri(Platform.script).parent.parent.path;
  await terminal.start('$here/../terminal_sim/terminal_sim');

  const config = McpServerConfig(
    name: 'Store Server',
    version: '1.0.1',
    capabilities: ServerCapabilities(
      tools: ToolsCapability(listChanged: true),
      resources: ResourcesCapability(listChanged: true),
    ),
  );

  final server = McpServer.createServer(config);
  final transport = McpServer.createStdioTransport().get();
  server.connect(transport);

  final bundleRoot =
      '${File.fromUri(Platform.script).parent.parent.parent.path}/store_bundle.mbd';
  final imagePort = await _serveMenuImages(bundleRoot);
  StoreServer(server, terminal, imagePort).register();

  // A stdio server lives as long as its client: when the client closes
  // the connection, the process ends with it.
  await transport.onClose;
  exit(0);
}

class StoreServer {
  StoreServer(this.server, this.terminal, this.imagePort);

  final Server server;
  final TerminalLink terminal;

  /// Loopback port the menu pictures are served from.
  final int imagePort;

  // Who this store is. The screens show it in their headers; none of the three
  // devices was told where it was installed.
  static const _storeName = 'Mill Lane Coffee';

  // The menu is the store's, not the tablet's. It lives here for the same
  // reason the orders do: change a price and every screen that shows a price
  // changes, without anyone touching a device. `tint` is the tile colour a
  // shop with no product photography still gets a legible menu from.
  static const List<Map<String, dynamic>> _menu = [
    // Every item carries its picture. They are drawn, not photographed —
    // `assets/menu/_render.mjs` makes them from each item's own tint, so the
    // picture and the colour a screen falls back to are the same shop.
    {'id': 'flat-white', 'name': 'Flat White', 'price': 480, 'category': 'Coffee', 'tint': '#e8cdb6', 'picture': 'bundle://assets/menu/flat-white.jpg'},
    {'id': 'cold-brew', 'name': 'Cold Brew', 'price': 500, 'category': 'Coffee', 'tint': '#d8b3ae', 'picture': 'bundle://assets/menu/cold-brew.jpg'},
    {'id': 'sparkling', 'name': 'Sparkling', 'price': 350, 'category': 'Coffee', 'tint': '#c8d3e0', 'picture': 'bundle://assets/menu/sparkling.jpg'},
    {'id': 'matcha-latte', 'name': 'Matcha Latte', 'price': 540, 'category': 'Tea', 'tint': '#cbd6b4', 'picture': 'bundle://assets/menu/matcha-latte.jpg'},
    {'id': 'hojicha', 'name': 'Hojicha', 'price': 520, 'category': 'Tea', 'tint': '#dcc4a8', 'picture': 'bundle://assets/menu/hojicha.jpg'},
    {'id': 'sourdough', 'name': 'Sourdough loaf', 'price': 650, 'category': 'Bakery', 'tint': '#e2cdaa', 'picture': 'bundle://assets/menu/sourdough.jpg'},
    {'id': 'egg-sandwich', 'name': 'Egg Sandwich', 'price': 650, 'category': 'Bakery', 'tint': '#d9d2c4', 'picture': 'bundle://assets/menu/egg-sandwich.jpg'},
  ];



  static const _categories = ['Coffee', 'Tea', 'Bakery'];
  String _activeCategory = 'Coffee';

  final List<Map<String, dynamic>> _orders = [];
  int _nextOrderId = 101;
  int _salesTotal = 0;
  // Tickets settled today. A till's rail carries the day's own figures — the
  // takings, how many tickets they came from, and what the average one was —
  // and all three are the shop's arithmetic, done here once.
  int _ticketsClosed = 0;
  String _lastApproval = '-';
  String _terminalState = 'unknown';
  String _lastMethod = '-';
  String _notice = '';
  int _lastRoundTripMs = -1;
  int _terminalApprovals = 0;

  void register() {
    _registerScreens();
    _registerTools();
  }

  // ---------------------------------------------------------------- screens
  //
  // Three resources, three screens. This is the whole mechanism behind "the
  // device becomes the terminal": a client says which screen it is asking for,
  // and gets that one. Adding a fourth kind of device — a queue display in the
  // window, a runner's phone — is one more entry here.
  void _registerScreens() {
    // Not const: the kiosk's category strip is assembled from a helper so the
    // lit and unlit chip cannot drift apart.
    final screens = <String, (String, String, Map<String, dynamic>)>{
      'ui://pages/kiosk': ('Self Order Kiosk', 'Customer-facing order screen', kioskDefinition),
      'ui://pages/pos': ('Counter POS', 'Owner-facing sales and payment screen', posDefinition),
      'ui://pages/kds': ('Kitchen Display', 'Kitchen order queue', kdsDefinition),
    };

    // MCP Serving §Rules 2 (Equivalence) — a served bundle must behave like the
    // same bundle installed locally. The host reads this document *before* the
    // UI and resolves every `bundle://` in the definition against the assets
    // declared here, exactly as it would for an installed bundle. Without it a
    // document that says `bundle://assets/menu/flat-white.jpg` has nothing to
    // resolve against and the reference is unresolvable (§6.12.4).
    server.addResource(
      uri: 'bundle://manifest.json',
      name: 'Store bundle',
      description: 'The bundle this server serves — manifest and assets',
      mimeType: 'application/json',
      handler: (requestedUri, params) async {
        _trace('read $requestedUri');
        return ReadResourceResult(
          contents: [
            ResourceContentInfo(
              uri: requestedUri,
              mimeType: 'application/json',
              text: jsonEncode(bundleDocument()),
            ),
          ],
        );
      },
    );

    // ui://app — the application itself. A player reads this first, then
    // follows its routes. ui://app/info is the metadata a launcher shows
    // before deciding to load anything (spec §11.6).
    const documents = <String, (String, String, Map<String, dynamic>)>{
      'ui://app': (
        'Mill Lane Coffee — store',
        'Ordering, counter and kitchen for one shop',
        applicationDefinition,
      ),
      'ui://app/info': (
        'App Info',
        'Lightweight application metadata (spec §11.6)',
        appInfoDefinition,
      ),
    };
    documents.forEach((uri, spec) {
      final (name, description, document) = spec;
      server.addResource(
        uri: uri,
        name: name,
        description: description,
        mimeType: 'application/json',
        handler: (requestedUri, params) async {
          _trace('read $requestedUri');
          return ReadResourceResult(
            contents: [
              ResourceContentInfo(
                uri: requestedUri,
                mimeType: 'application/json',
                text: jsonEncode(document),
              ),
            ],
          );
        },
      );
    });

    screens.forEach((uri, spec) {
      final (name, description, definition) = spec;
      server.addResource(
        uri: uri,
        name: name,
        description: description,
        mimeType: 'application/json',
        handler: (requestedUri, params) async {
          _trace('read $requestedUri');
          return ReadResourceResult(
            contents: [
              ResourceContentInfo(
                uri: requestedUri,
                mimeType: 'application/json',
                text: jsonEncode(definition),
              ),
            ],
          );
        },
      );
    });
  }

  // ------------------------------------------------------------------ tools
  void _registerTools() {
    // A customer taps a menu button on the tablet. The order is the store's
    // business, so it lives here — not in the tablet, which keeps no state of
    // its own worth losing.
    server.addTool(
      name: 'order.create',
      description: 'Place an order from the kiosk',
      inputSchema: const {
        'type': 'object',
        'properties': {
          'item': {'type': 'string'},
          'price': {'type': 'number'},
        },
      },
      handler: (args) async {
        final item = (args['item'] as String?) ?? 'Item';
        final price = (args['price'] as num?)?.toInt() ?? 0;
        final id = _nextOrderId++;
        _orders.add({
          'id': id,
          'item': item,
          'price': price,
          'state': 'cooking',
          'paid': false,
          // The kitchen screen shows how long a ticket has been waiting, so the
          // moment it was placed has to be part of the order, not of a screen.
          'placedAt': DateTime.now().millisecondsSinceEpoch,
        });
        _notice = 'Order #$id placed';
        return _state();
      },
    );

    // The kitchen clears the oldest ticket. Same state, different screen — the
    // cook never sees prices and the customer never sees the queue mechanics.
    server.addTool(
      name: 'kitchen.done',
      description: 'Bump a ticket. With an id, that ticket; without one, the '
          'oldest still cooking',
      inputSchema: const {
        'type': 'object',
        'properties': {
          'id': {'type': 'integer'},
        },
      },
      handler: (args) async {
        final open = _orders.where((o) => o['state'] == 'cooking').toList();
        if (open.isEmpty) {
          _notice = 'Nothing to finish';
          return _state();
        }
        // A cook bumps the ticket they just finished, which is not always the
        // oldest one — a sandwich started later can leave the pass first. The
        // id comes from the card that was tapped.
        final wanted = (args['id'] as num?)?.toInt();
        final target = wanted == null
            ? open.first
            : open.firstWhere((o) => o['id'] == wanted, orElse: () => open.first);
        target['state'] = 'ready';
        _notice = 'Order #${target['id']} ready';
        return _state();
      },
    );

    // Payment. Note what this handler does *not* do: it does not read a card,
    // it does not decide whether the customer may pay, it does not talk to an
    // acquirer. It totals what is owed, asks the terminal, and records the verdict.
    // Everything between "ask" and "verdict" happens inside certified hardware
    // this sample never opens.
    //
    // How a ticket is tendered decides whether certified hardware is involved
    // at all. Card goes out to the terminal; cash never leaves this process and
    // is settled at the drawer; split does both for one ticket. That difference
    // is the reason a till has tender keys instead of one Pay button, and it is
    // real here rather than three labels on the same call.
    server.addTool(
      name: 'payment.charge',
      description: 'Settle the open orders by card, by cash, or split between '
          'the two',
      inputSchema: const {
        'type': 'object',
        'properties': {
          'method': {
            'type': 'string',
            'enum': ['card', 'cash', 'split'],
            'description': 'card and split reach the terminal; cash does not',
          },
        },
      },
      handler: (args) async {
        final method = switch (args['method']) {
          'cash' => 'cash',
          'split' => 'split',
          _ => 'card',
        };
        final unpaid = _orders.where((o) => o['paid'] == false).toList();
        if (unpaid.isEmpty) {
          _notice = 'Nothing to charge';
          return _state();
        }
        final amount = unpaid.fold<int>(0, (sum, o) => sum + (o['price'] as int));
        // Split takes the odd cent on the card side, the way a till rounds the
        // drawer half down so the cash count stays whole.
        final onCard = switch (method) {
          'cash' => 0,
          'split' => amount - (amount ~/ 2),
          _ => amount,
        };
        final inCash = amount - onCard;

        void settle(String approval, int roundTripMs) {
          for (final o in unpaid) {
            o['paid'] = true;
          }
          _salesTotal += amount;
          _ticketsClosed += 1;
          _lastApproval = approval;
          _lastMethod = method;
          _lastRoundTripMs = roundTripMs;
        }

        if (onCard == 0) {
          // Nothing to authorize. The drawer is the whole transaction, so there
          // is no round trip to report — saying "0 ms" would invent one.
          settle('CASH ${_money(inCash)}', -1);
          _notice = 'Cash ${_money(amount)} — terminal not used';
          stderr.writeln('[charge] cash amount=$amount (terminal untouched)');
          return _state();
        }

        final started = DateTime.now();
        try {
          final result = await terminal.call('terminal.authorize', {'amount': onCard});
          final elapsed = DateTime.now().difference(started);

          final code = '${result['approvalCode']} (${result['last4']})';
          settle(inCash == 0 ? code : '$code + cash ${_money(inCash)}',
              elapsed.inMilliseconds);
          _notice = method == 'split'
              ? 'Approved ${_money(onCard)} on card, ${_money(inCash)} in cash'
              : 'Approved ${_money(onCard)} in ${elapsed.inMilliseconds} ms';
          stderr.writeln('[charge] method=$method onCard=$onCard '
              'inCash=$inCash approval=${result['approvalCode']} '
              'roundTripMs=${elapsed.inMilliseconds}');
        } on TimeoutException {
          // A timeout is not a decline. We do not know what the terminal did,
          // so we say exactly that instead of guessing.
          _notice = 'Terminal did not answer — check the receipt before retrying';
          stderr.writeln('[charge] TIMEOUT method=$method onCard=$onCard');
        } on StateError catch (e) {
          _notice = 'Declined: ${e.message}';
          stderr.writeln('[charge] refused: ${e.message}');
        }
        return _state();
      },
    );

    server.addTool(
      name: 'terminal.check',
      description: 'Read the card terminal status',
      inputSchema: const {'type': 'object', 'properties': {}},
      handler: (args) async {
        try {
          final r = await terminal.call('terminal.status');
          _terminalState = r['ready'] == true ? 'ready (${r['model']})' : 'not ready';
          _terminalApprovals = (r['approvedCount'] as num?)?.toInt() ?? 0;
          _notice = 'Terminal ${r['model']} · $_terminalApprovals approvals';
        } on TimeoutException {
          _terminalState = 'unreachable';
          _notice = 'Terminal unreachable';
        }
        return _state();
      },
    );

    // The customer taps a category. Which one is showing is the store's state
    // like everything else — the tablet does not remember it, and the counter
    // screen could switch it just as well.
    server.addTool(
      name: 'menu.select',
      description: 'Show one category of the menu on the kiosk',
      inputSchema: const {
        'type': 'object',
        'properties': {
          'category': {'type': 'string'},
        },
      },
      handler: (args) async {
        final wanted = (args['category'] as String?) ?? '';
        if (_categories.contains(wanted)) {
          _activeCategory = wanted;
          _notice = '$wanted';
        }
        // The category IS the menu, so this one answers with the heavy half.
        return _menuState();
      },
    );

    // The menu carries its photographs, so it is the heavy half of what a
    // screen needs — and the half that almost never changes. Asking for it
    // separately keeps `store.sync` small enough to run on every tap: with the
    // pictures folded in, one snapshot was 253,428 characters and 253,048 of
    // them were the menu.
    server.addTool(
      name: 'menu.list',
      description: 'The published menu for the category on show, with pictures',
      inputSchema: const {'type': 'object', 'properties': {}},
      handler: (args) async => _menuState(),
    );

    // Any screen can pull the current picture without changing anything.
    server.addTool(
      name: 'store.sync',
      description: 'Fetch the current store state',
      inputSchema: const {'type': 'object', 'properties': {}},
      handler: (args) async => _state(),
    );

    // Hands back the raw lines that crossed the adapter link. This exists for
    // the write-up: a claim that the adapter really talked to the terminal is
    // worth less than the bytes it sent and received.
    server.addTool(
      name: 'terminal.transcript',
      description: 'Return the raw request/reply lines exchanged with the terminal',
      inputSchema: const {'type': 'object', 'properties': {}},
      handler: (args) async => CallToolResult(
        content: [TextContent(text: jsonEncode({'lines': terminal.transcript}))],
      ),
    );
  }

  /// Every tool answers with the same snapshot, so each screen binds the parts
  /// it shows and ignores the rest. One shape, three readings.
  void _traceTool(String name, int size) => _trace('tool $name -> $size chars');

  CallToolResult _state() {
    final snapshot = {
      'orders': _orders,
      'queueCount': _orders.where((o) => o['state'] == 'cooking').length,
      'salesTotal': _salesTotal,
      'lastApproval': _lastApproval,
      'terminal': _terminalState,
      'notice': _notice,
      'lastRoundTripMs': _lastRoundTripMs,
      'lastMethod': _lastMethod,
      // The round trip is only meaningful when there was one. A cash ticket
      // never asked the terminal anything, so the till says so instead of
      // printing a zero that reads like a very fast approval.
      'lastRoundTripLabel':
          _lastRoundTripMs < 0 ? 'no terminal round trip' : '$_lastRoundTripMs ms',
      'terminalApprovals': _terminalApprovals,
      // --- what the screens draw themselves from ---------------------------
      'storeName': _storeName,
      // Category chips, each already knowing whether it is the one showing —
      // a screen should not have to compare strings to style a chip.
      'categories': [
        for (final c in _categories)
          {
            'name': c,
            // Which chip is lit. The screen holds both spellings of a chip and
            // renders the one this boolean selects; it never compares the
            // category name against anything.
            'active': c == _activeCategory,
          },
      ],
      // The open ticket, pre-totalled. The button that charges it says the
      // amount out loud, and that amount is computed once, here.
      'openCount': _open.length,
      'openTotal': _openTotal,
      'openTotalLabel': _money(_openTotal),
      'salesTotalLabel': _money(_salesTotal),
      // The day so far. An average over no tickets is not zero, it is nothing
      // to average — the till says so rather than printing 0.00, which would
      // read as a day of free coffee.
      'ticketsClosed': _ticketsClosed,
      'avgTicketLabel':
          _ticketsClosed == 0 ? '-' : _money(_salesTotal ~/ _ticketsClosed),
      'lines': [
        for (final o in _open)
          {
            'id': o['id'],
            'item': o['item'],
            'priceLabel': _money(o['price'] as int),
            'state': o['state'],
            'waited': _waited(o),
          },
      ],
      // The kitchen queue. Each ticket carries how long it has been waiting and
      // the colour that length of wait means, because "how late is late" is a
      // shop rule, not a screen rule — a bakery and a bar draw the line in
      // different places. Chrome still comes from the theme; this is the same
      // kind of value as a menu item's tint, where the colour IS the datum.
      'queue': [
        for (final o in _orders.where((o) => o['state'] == 'cooking'))
          {
            'id': o['id'],
            'item': o['item'],
            'waited': _waited(o),
            'age': _ageOf(o),
            'tone': _toneFor(o),
          },
      ],
      'oldestWait': () {
        final cooking =
            _orders.where((o) => o['state'] == 'cooking').toList();
        return cooking.isEmpty ? '-' : _waited(cooking.first);
      }(),
    };
    final text = jsonEncode(snapshot);
    _traceTool('store.sync', text.length);
    return CallToolResult(content: [TextContent(text: text)]);
  }

  /// The menu half — pictures included. Fetched when a screen opens and after
  /// the category changes, not on every tap.
  CallToolResult _menuState() {
    final snapshot = {
      'menu': [
        for (final m in _menu)
          if (m['category'] == _activeCategory)
            {
              ...m,
              'priceLabel': _money(m['price'] as int),
              // Two transports, because two kinds of server exist.
              //
              // `url`   — this process opens a loopback port and hands out an
              //           address. The client's image cache keys on it, so the
              //           bytes cross once. What a desktop or a shop PC does.
              // `inline`— the bytes ride in the state snapshot as a data URI.
              //           What a board does: an STM32 or ESP32 speaking over
              //           serial has no port to open, and a site that forbids
              //           anything but the local link has none either.
              //
              // The second is the worst case, so it is the one that has to be
              // measured. `STORE_ASSET_MODE=inline` selects it.
              'picture': m['picture'] == null
                  ? ''
                  : _pictureRef(m['picture'] as String),
            },
      ],
    };
    final text = jsonEncode(snapshot);
    _traceTool('menu.list', text.length);
    return CallToolResult(content: [TextContent(text: text)]);
  }

  List<Map<String, dynamic>> get _open =>
      _orders.where((o) => o['paid'] == false).toList();

  int get _openTotal =>
      _open.fold<int>(0, (sum, o) => sum + (o['price'] as int));

  /// How long a ticket has been waiting, in the shape a cook reads at a glance.
  static String _waited(Map<String, dynamic> order) {
    final placed = order['placedAt'] as int?;
    if (placed == null) return '';
    final s = (DateTime.now().millisecondsSinceEpoch - placed) ~/ 1000;
    return s < 60 ? '${s}s' : '${s ~/ 60}m ${s % 60}s';
  }

  static int _secondsWaited(Map<String, dynamic> order) {
    final placed = order['placedAt'] as int?;
    if (placed == null) return 0;
    return (DateTime.now().millisecondsSinceEpoch - placed) ~/ 1000;
  }

  /// The shop's own service standard, in one place: under two minutes is fine,
  /// under four is worth watching, past that the cook should be told loudly.
  /// The kitchen screen renders the verdict; it does not hold the rule.
  static String _ageOf(Map<String, dynamic> order) {
    final s = _secondsWaited(order);
    if (s < 120) return 'fresh';
    if (s < 240) return 'watch';
    return 'late';
  }

  static const _tones = {
    'fresh': '#4f7a5b',
    'watch': '#b7791f',
    'late': '#c0392b',
  };

  static String _toneFor(Map<String, dynamic> order) => _tones[_ageOf(order)]!;

  /// How a picture reaches the screen — an address, or the bytes themselves.
  ///
  /// A board has no second transport: no HTTP port, sometimes nothing but a
  /// serial line. Then the only way a picture reaches the screen is inside the
  /// state snapshot, and every byte of it crosses on every snapshot that
  /// carries the menu. That is the case worth measuring.
  static final bool inlineAssets =
      Platform.environment['STORE_ASSET_MODE'] == 'inline';

  String _pictureRef(String bundleUri) {
    if (inlineAssets) return resolveBundleAsset(bundleUri) ?? '';
    return 'http://127.0.0.1:$imagePort/menu/${bundleUri.split('/').last}';
  }

  /// The bundle document the host reads at `bundle://manifest.json`.
  ///
  /// Assets carry their bytes inline (base64) so the served bundle is
  /// self-contained over the wire — the same shape an installed bundle has on
  /// disk, which is what makes the two behave identically.
  static Map<String, dynamic> bundleDocument() {
    final root = File.fromUri(Platform.script).parent.parent.parent.path;
    final dir = Directory('$root/store_bundle.mbd/assets/menu');
    final assets = <Map<String, dynamic>>[];
    if (dir.existsSync()) {
      for (final f in dir.listSync().whereType<File>()) {
        final name = f.path.split('/').last;
        if (name.startsWith('.')) continue;
        assets.add({
          'path': 'assets/menu/$name',
          'type': 'image',
          'mimeType': name.endsWith('.png') ? 'image/png' : 'image/jpeg',
          'encoding': 'base64',
          'content': base64Encode(f.readAsBytesSync()),
        });
      }
    }
    final manifest = jsonDecode(
      File('$root/store_bundle.mbd/manifest.json').readAsStringSync(),
    ) as Map<String, dynamic>;
    return {
      ...manifest,
      'assets': {'schemaVersion': '1.0.0', 'assets': assets},
    };
  }

  /// The store's bundle sits beside the server. `bundle://assets/...` is how a
  /// definition names something inside it; this turns that into something a
  /// screen can actually draw — a data URI, which is what `BundleAssetProvider`
  /// produces in its online mode. The bytes travel with the screen, so a tablet
  /// that has never seen this shop before still shows the photographs.
  static final Map<String, String> _assetCache = {};

  static String? resolveBundleAsset(String uri) {
    if (!uri.startsWith('bundle://')) return uri;
    final cached = _assetCache[uri];
    if (cached != null) return cached;
    final rel = uri.substring('bundle://'.length);
    final root = File.fromUri(Platform.script).parent.parent.parent.path;
    final f = File('$root/store_bundle.mbd/$rel');
    if (!f.existsSync()) {
      _trace('asset MISSING $uri -> ${f.path}');
      return null;
    }
    final ext = rel.split('.').last.toLowerCase();
    final mime = ext == 'png' ? 'image/png' : 'image/jpeg';
    final value = 'data:$mime;base64,${base64Encode(f.readAsBytesSync())}';
    _assetCache[uri] = value;
    _trace('asset $uri -> ${value.length} chars');
    return value;
  }

  /// Money is formatted once, on the side that owns it. A screen that had to
  /// group digits itself would group them differently on the next screen.
  ///
  /// The screens are English and the same picture is shown to readers in four
  /// languages, so the figures carry no national currency symbol — a price is
  /// a number with two decimals and the shop's own signage says the rest.
  static String _money(int cents) {
    final whole = (cents ~/ 100).toString();
    final buf = StringBuffer();
    for (var i = 0; i < whole.length; i++) {
      if (i > 0 && (whole.length - i) % 3 == 0) buf.write(',');
      buf.write(whole[i]);
    }
    return '\$$buf.${(cents % 100).toString().padLeft(2, '0')}';
  }
}
