/// The three screens, as definitions.
///
/// One server, three resources. A device that connects asks for the screen that
/// matches what it is — a tablet asks for `ui://kiosk`, the counter PC asks for
/// `ui://pos`, the kitchen display asks for `ui://kds` — and gets a different
/// screen back. None of the three devices has an app built for it.
///
/// To retarget this sample at another trade, these three maps are what you
/// edit: the menu items, the labels, the columns. The tools underneath and the
/// adapter below them do not change.
///
/// Nothing here holds a value. Every number, name and price on these screens
/// arrives as state from the server — the definitions only say where it goes.
library;

/// The screens name colours by role, never by hex. Every one of these resolves
/// through `_storeTheme` below — spec 05_Theme §5.3, bound as `{{theme.color.*}}`.
const _ink = '{{theme.color.onSurface}}';
const _muted = '{{theme.color.onSurfaceVariant}}';
const _accent = '{{theme.color.primary}}';
const _hair = '{{theme.color.outline}}';
const _surface = '{{theme.color.surface}}';
// The page ground. `background` is legacy (spec §5.3.1 — it resolves as
// `surface`, so declaring it would silently give the card colour);
// `surfaceContainerHighest` is the canonical role for a ground that sits
// behind the surfaces.
const _canvas = '{{theme.color.surfaceContainerHighest}}';
const _warn = '{{theme.color.warning}}';

/// Money and counts are set in a fixed-width face so columns of them line up
/// and a changing total does not shift the layout under the customer's finger.
const _mono = 'JetBrainsMono';

/// The store's look, in one place.
///
/// Spec 05_Theme: a definition carries `runtime.services.theme`, and widgets
/// reach it with `{{theme.color.<role>}}` / `{{theme.spacing.<slot>}}` rather
/// than repeating hex. Change the shop's colour here and all three screens
/// change — which is the same argument as the menu living on the server.
const Map<String, dynamic> _storeTheme = {
  'mode': 'light',
  'color': {
    'primary': '#0f9b78',
    'onPrimary': '#ffffff',
    'primaryContainer': '#d7f2e8',
    'onPrimaryContainer': '#06392c',
    'surface': '#ffffff',
    'onSurface': '#0e1b2a',
    'surfaceContainerHighest': '#f5f6f8',
    'onSurfaceVariant': '#8a97a2',
    
    
    'outline': '#e6e9ee',
    'outlineVariant': '#eef1f4',
    'error': '#b3261e',
    'onError': '#ffffff',
    'warning': '#b45309',
    'onWarning': '#ffffff',
    'inverseSurface': '#0b1015',
    'inverseOnSurface': '#e6edf3',
  },
  'spacing': {
    'xxs': 2, 'xs': 4, 'sm': 8, 'md': 16, 'lg': 24, 'xl': 32, '2xl': 48,
  },
  'shape': {
    'none': 0, 'extraSmall': 4, 'small': 8, 'medium': 12, 'large': 16,
    'extraLarge': 28, 'full': 999,
  },
  // Spec 5.17 — the faces the screens ask for by name.
  'fonts': {
    'JetBrainsMono': {'source': 'asset', 'family': 'JetBrainsMono'},
  },
};

/// One category chip, in the two states a strip of them can be in. Written
/// once here and emitted twice into the document, so the two spellings cannot
/// drift apart — the chip that is lit is the same chip.
Map<String, dynamic> _categoryChip(String variant) => {
      'type': 'button',
      'label': '{{item.name}}',
      // A button's colour comes from its variant and the theme, never from
      // per-widget hex.
      'variant': variant,
      'onTap': {
        'type': 'tool',
        'tool': 'menu.select',
        'params': {'category': '{{item.name}}'},
      },
    };

/// Every screen starts from the same shape of state, and the application
/// declares it once. Tool results overwrite these keys, so a screen only ever
/// renders what the server actually returned.
const Map<String, dynamic> _initialState = {
  'storeName': '',
  'orders': <dynamic>[],
  'menu': <dynamic>[],
  'categories': <dynamic>[],
  'lines': <dynamic>[],
  'queue': <dynamic>[],
  'queueCount': 0,
  'openCount': 0,
  'openTotalLabel': '0',
  'salesTotalLabel': '0',
  'lastApproval': '-',
  'lastMethod': '-',
  'lastRoundTripLabel': '',
  'ticketsClosed': 0,
  'avgTicketLabel': '-',
  'oldestWait': '-',
  'terminal': 'unknown',
  'notice': '',
};

/// The store's app.
///
/// Spec §1.2 — an `application` owns the routes, the theme and the app-wide
/// state; a `page` is what a route resolves to. The three screens are three
/// routes of ONE published app, not three loose documents: that is why they
/// share a theme without any of them carrying one.
/// The store's app.
///
/// Spec §1.2 and the resource convention every server app here follows:
///   ui://app        the application — routes, theme, navigation, initial state
///   ui://app/info   lightweight metadata a launcher reads without loading it
///   ui://pages/*    the pages the routes resolve to
///
/// Three stations are three routes of ONE app, which is why they share a theme
/// none of them declares. A station is a tab, not a separate document.
const Map<String, dynamic> applicationDefinition = {
  'type': 'application',
  'version': '1.3',
  'id': 'coffee.milllane.store',
  'title': 'Mill Lane Coffee — store',
  'description': 'Ordering, counter and kitchen for one shop.',
  'theme': _storeTheme,
  'initialRoute': '/kiosk',
  'routes': {
    '/kiosk': 'ui://pages/kiosk',
    '/pos': 'ui://pages/pos',
    '/kds': 'ui://pages/kds',
  },
  'navigation': {
    'type': 'tabs',
    'items': [
      // Names come from the runtime's icon catalogue (utils/icon_resolver.dart,
      // ~285 Material names). Anything outside it renders as `help_outline`,
      // which is what `point_of_sale` / `receipt_long` / `soup_kitchen` did.
      {'title': 'Order', 'icon': 'shopping_cart', 'route': '/kiosk'},
      {'title': 'Till', 'icon': 'payment', 'route': '/pos'},
      {'title': 'Kitchen', 'icon': 'storefront', 'route': '/kds'},
    ],
  },
  'state': {'initial': _initialState},
  // Once per session: the menu carries the shop's photographs and changes
  // about as often as the shop repaints, so fetching it per route entry is
  // what made tab switching stutter.
  //
  'onInit': {'type': 'tool', 'tool': 'menu.list', 'params': {}},
};

/// Spec §11.6 — what a launcher shows before it loads anything.
const Map<String, dynamic> appInfoDefinition = {
  'id': 'coffee.milllane.store',
  'title': 'Mill Lane Coffee — store',
  'description': 'Ordering, counter and kitchen for one shop.',
  'version': '1.0.0',
  'publisher': {'name': 'Mill Lane Coffee'},
};

// ---------------------------------------------------------------------------
// Kiosk — the tablet at the counter edge, stood on its end.
//
// Read top to bottom it is: who this is, what you can pick, what you have
// picked, what it costs. The customer never sees the word "state".
// ---------------------------------------------------------------------------
final Map<String, dynamic> kioskDefinition = {
  'type': 'page',
  'metadata': {'title': 'Self Order Kiosk'},
  // Spec §1.5.2 — the instance survives a tab switch now, so this runs once
  // per session, not per entry. Only the light half belongs here; the menu is
  // fetched by the application.
  'onInit': {'type': 'tool', 'tool': 'store.sync', 'params': {}},
  'state': {'initial': _initialState},
  'content': {
    'type': 'container',
    'decoration': {'color': _canvas},
    'child': {
      'type': 'linear',
      'direction': 'vertical',
      'crossAxisAlignment': 'stretch',
      'children': [
        // Header — the screen says where it is standing.
        {
          'type': 'container',
          'padding': {'left': 22, 'right': 22, 'top': 22, 'bottom': 18},
          'decoration': {
            'color': _surface,
            'border': {'bottom': true, 'color': _hair, 'width': 1},
          },
          'child': {
            'type': 'linear',
            'direction': 'vertical',
            'gap': 4,
            'children': [
              {
                'type': 'text',
                'content': 'Order here',
                'style': {'fontSize': 26, 'fontWeight': 'bold', 'color': _ink},
              },
              {
                'type': 'text',
                'content': '{{storeName}} · Counter 2',
                'style': {'fontSize': 14, 'color': _muted},
              },
            ],
          },
        },
        // Category chips. Which one is lit is the server's answer, not a
        // comparison done here.
        {
          'type': 'container',
          'padding': {'left': 22, 'right': 22, 'top': 16, 'bottom': 4},
          // A row that scrolls sideways has no height of its own to offer, so
          // the chip strip is given one here.
          'height': 62,
          'child': {
            'type': 'list',
            'items': '{{categories}}',
            'scrollDirection': 'horizontal',
            'shrinkWrap': true,
            'itemSpacing': 8,
            // Lit and unlit are two spellings of the chip, and the server's
            // `active` decides which one is drawn.
            //
            // The shorter authoring — `"variant": "{{item.active ? ...}}"` —
            // is not available: `variant` is an enum property (spec 02_Widgets §2.6.1,
            // `enum: [elevated, filled, outlined, text, icon]`), and a property
            // is bindable only where its type says `| binding`. A document that
            // binds it fails validation outright, which is the correct loud
            // answer and is what this strip used to do quietly.
            'itemTemplate': {
              'type': 'conditional',
              'condition': '{{item.active}}',
              'then': _categoryChip('filled'),
              'else': _categoryChip('text'),
            },
          },
        },
        // The menu, as published — a product grid, not a list. The picture
        // carries the card and the price sits under the name, which is how a
        // customer reads a counter display: by the thing, then by the number.
        {
          'type': 'expanded',
          'child': {
            'type': 'box',
            'padding': {'left': 18, 'right': 18, 'top': 14, 'bottom': 14},
            'child': {
              'type': 'grid',
              'items': '{{menu}}',
              'columns': 3,
              'rowGap': 14,
              'columnGap': 14,
              // The caption under a picture has a fixed height (~72) and the
              // picture takes what is left, so the cell only has to be tall
              // enough for both. Three columns keep a whole row, button
              // included, inside a desktop window; a counter tablet shows
              // the same three narrower.
              'itemAspectRatio': 1.25,
              'emptyMessage': 'Nothing in this category today',
              'itemTemplate': {
                'type': 'box',
                'decoration': {
                  'color': _surface,
                  'borderRadius': 16,
                  'border': {'color': _hair, 'width': 1},
                },
                'child': {
                  'type': 'linear',
                  'direction': 'vertical',
                  'alignment': 'stretch',
                  'children': [
                    {
                      // The photograph the shop published, carried in its
                      // bundle. Items it never photographed fall back to their
                      // colour — a menu stays legible without pictures.
                      //
                      // The picture takes the slack rather than a fixed band:
                      // the same menu is shown on a counter tablet and on a
                      // desktop window, and a fixed height turns any cell
                      // shorter than the author guessed into an overflow. The
                      // caption keeps its room; the picture gives.
                      'type': 'expanded',
                      'child': {
                        'type': 'image',
                        'src': '{{item.picture}}',
                        'fit': 'cover',
                        'fallback': {
                          'type': 'box',
                          'decoration': {'color': '{{item.tint}}'},
                        },
                      },
                    },
                    {
                      'type': 'box',
                      'padding': {
                        'left': 14,
                        'right': 14,
                        'top': 12,
                        'bottom': 12
                      },
                      'child': {
                        'type': 'linear',
                        'direction': 'vertical',
                        'gap': 8,
                        'children': [
                          {
                            'type': 'text',
                            'content': '{{item.name}}',
                            'style': {
                              'fontSize': 16,
                              'fontWeight': 'bold',
                              'color': _ink
                            },
                          },
                          {
                            'type': 'linear',
                            'direction': 'horizontal',
                            'crossAxisAlignment': 'center',
                            'children': [
                              {
                                'type': 'text',
                                'content': '{{item.priceLabel}}',
                                'style': {
                                  'fontSize': 16,
                                  'fontFamily': _mono,
                                  'color': _ink
                                },
                              },
                              {'type': 'spacer'},
                              {
                                'type': 'button',
                                'label': 'Add',
                                'variant': 'filled',
                                'onTap': {
                                  'type': 'tool',
                                  'tool': 'order.create',
                                  'params': {
                                    'item': '{{item.name}}',
                                    'price': '{{item.price}}',
                                  },
                                },
                              },
                            ],
                          },
                        ],
                      },
                    },
                  ],
                },
              },
            },
          },
        },
        // The bar the customer's eye ends on: what is in the basket and what
        // it comes to. Both counted by the server.
        {
          'type': 'container',
          'padding': {'left': 22, 'right': 22, 'top': 16, 'bottom': 20},
          'decoration': {
            'color': _surface,
            'border': {'top': true, 'color': _hair, 'width': 1},
          },
          'child': {
            'type': 'linear',
            'direction': 'horizontal',
            'crossAxisAlignment': 'center',
            'children': [
              {
                'type': 'linear',
                'direction': 'vertical',
                'gap': 3,
                'children': [
                  {
                    'type': 'text',
                    'content': '{{openCount}} items',
                    'style': {'fontSize': 13, 'color': _muted},
                  },
                  {'type': 'text', 'content': '{{openTotalLabel}}', 'style': {'fontSize': 26, 'fontFamily': _mono, 'color': _ink}},
                ],
              },
              {'type': 'spacer'},
              {
                'type': 'text',
                'content': '{{notice}}',
                'style': {'fontSize': 13, 'color': _accent},
              },
            ],
          },
        },
      ],
    },
  },
};

// ---------------------------------------------------------------------------
// POS — the counter machine, two columns: what is owed, and how it gets paid.
// ---------------------------------------------------------------------------
const Map<String, dynamic> posDefinition = {
  'type': 'page',
  'metadata': {'title': 'Counter POS'},
  // Spec §1.5.3 — top-level hook, not wrapped in `lifecycle`.
  'onInit': {'type': 'tool', 'tool': 'store.sync', 'params': {}},
  'state': {'initial': _initialState},
  'content': {
    'type': 'container',
    'decoration': {'color': _canvas},
    'child': {
      'type': 'linear',
      'direction': 'horizontal',
      'children': [
        // Left — the open ticket.
        {
          'type': 'expanded',
          'flex': 3,
          'child': {
            'type': 'container',
            'decoration': {'color': _surface},
            'padding': {'all': 22},
            'child': {
              'type': 'linear',
              'direction': 'vertical',
              'gap': 14,
              'children': [
                {
                  'type': 'linear',
                  'direction': 'horizontal',
                  'crossAxisAlignment': 'center',
                  'children': [
                    {
                      'type': 'text',
                      'content': 'Checkout',
                      'style': {
                        'fontSize': 22,
                        'fontWeight': 'bold',
                        'color': _ink
                      },
                    },
                    {'type': 'spacer'},
                    {
                      'type': 'text',
                      'content': 'POS-04 · {{storeName}}',
                      'style': {
                        'fontSize': 12,
                        'fontFamily': _mono,
                        'color': _muted
                      },
                    },
                  ],
                },
                {
                  'type': 'expanded',
                  'child': {
                    'type': 'list',
                    'items': '{{lines}}',
                    'shrinkWrap': true,
                    'itemSpacing': 8,
                    'emptyMessage': 'No open ticket',
                    'itemTemplate': {
                      'type': 'container',
                      'padding': {
                        'left': 14,
                        'right': 14,
                        'top': 13,
                        'bottom': 13
                      },
                      'decoration': {
                        'color': _surface,
                        'borderRadius': 10,
                        'border': {'color': _hair, 'width': 1},
                      },
                      'child': {
                        'type': 'linear',
                        'direction': 'horizontal',
                        'crossAxisAlignment': 'center',
                        'children': [
                          {
                            'type': 'text',
                            'content': '{{item.item}}',
                            'style': {'fontSize': 15, 'color': _ink},
                          },
                          {'type': 'spacer'},
                          {
                            'type': 'text',
                            'content': '#{{item.id}}',
                            'style': {
                              'fontSize': 12,
                              'fontFamily': _mono,
                              'color': _muted
                            },
                          },
                          {
                            'type': 'container',
                            'padding': {'left': 16},
                            'child': {'type': 'text', 'content': '{{item.priceLabel}}', 'style': {'fontSize': 15, 'fontFamily': _mono, 'color': _ink}},
                          },
                        ],
                      },
                    },
                  },
                },
                {
                  'type': 'linear',
                  'direction': 'horizontal',
                  'crossAxisAlignment': 'end',
                  'children': [
                    {
                      'type': 'text',
                      'content': 'Total',
                      'style': {'fontSize': 14, 'color': _muted},
                    },
                    {'type': 'spacer'},
                    {'type': 'text', 'content': '{{openTotalLabel}}', 'style': {'fontSize': 34, 'fontFamily': _mono, 'color': _ink}},
                  ],
                },
              ],
            },
          },
        },
        // Right — tender. The card rail is a separate box on purpose: nothing
        // in this column knows a card number.
        {
          'type': 'expanded',
          'flex': 2,
          'child': {
            'type': 'container',
            'padding': {'all': 22},
            'child': {
              'type': 'linear',
              'direction': 'vertical',
              'gap': 14,
              'children': [
                // What is owed, said once and large. A till's right column is
                // read in one glance while the customer is already reaching
                // for a card, so the number comes before the keys.
                {
                  'type': 'container',
                  'padding': {'all': 18},
                  'decoration': {
                    'color': _surface,
                    'borderRadius': 14,
                    'border': {'color': _hair, 'width': 1},
                  },
                  'child': {
                    'type': 'linear',
                    'direction': 'vertical',
                    'gap': 6,
                    'children': [
                      {
                        'type': 'linear',
                        'direction': 'horizontal',
                        'crossAxisAlignment': 'center',
                        'children': [
                          {
                            'type': 'text',
                            'content': 'AMOUNT DUE',
                            'style': {
                              'fontSize': 11,
                              'color': _muted,
                              'letterSpacing': 1.6
                            },
                          },
                          {'type': 'spacer'},
                          {
                            'type': 'text',
                            'content': '{{openCount}} items',
                            'style': {'fontSize': 12, 'color': _muted},
                          },
                        ],
                      },
                      {
                        'type': 'text',
                        'content': '{{openTotalLabel}}',
                        'style': {
                          'fontSize': 40,
                          'fontFamily': _mono,
                          'color': _ink
                        },
                      },
                    ],
                  },
                },
                {
                  'type': 'text',
                  'content': 'TENDER',
                  'style': {
                    'fontSize': 11,
                    'color': _muted,
                    'letterSpacing': 1.6
                  },
                },
                // The tender keys. Three keys rather than one Pay button
                // because the choice decides whether certified hardware is
                // involved at all: card and split go out to the terminal, cash
                // never leaves the shop's own process.
                {
                  'type': 'linear',
                  'direction': 'horizontal',
                  'gap': 10,
                  'children': [
                    {
                      'type': 'expanded',
                      'child': {
                        'type': 'button',
                        'label': 'Card',
                        // Spec: `filled` takes the theme's primary. Naming
                        // colours on the button is outside the spec and
                        // stopped resolving once they were theme bindings
                        // rather than literals.
                        'variant': 'filled',
                        'onTap': {
                          'type': 'tool',
                          'tool': 'payment.charge',
                          'params': {'method': 'card'},
                        },
                      },
                    },
                    {
                      'type': 'expanded',
                      'child': {
                        'type': 'button',
                        'label': 'Cash',
                        'variant': 'outlined',
                        'onTap': {
                          'type': 'tool',
                          'tool': 'payment.charge',
                          'params': {'method': 'cash'},
                        },
                      },
                    },
                    {
                      'type': 'expanded',
                      'child': {
                        'type': 'button',
                        'label': 'Split',
                        'variant': 'outlined',
                        'onTap': {
                          'type': 'tool',
                          'tool': 'payment.charge',
                          'params': {'method': 'split'},
                        },
                      },
                    },
                  ],
                },
                // The terminal's own account of itself. Every line here came
                // back over the adapter link; none of it is this screen's
                // opinion of what probably happened.
                {
                  'type': 'container',
                  'padding': {'all': 16},
                  'decoration': {
                    'color': _surface,
                    'borderRadius': 12,
                    'border': {'color': _hair, 'width': 1},
                  },
                  'child': {
                    'type': 'linear',
                    'direction': 'vertical',
                    'gap': 10,
                    'children': [
                      {
                        'type': 'linear',
                        'direction': 'horizontal',
                        'crossAxisAlignment': 'center',
                        'children': [
                          {
                            'type': 'text',
                            'content': 'TERMINAL',
                            'style': {
                              'fontSize': 11,
                              'color': _muted,
                              'letterSpacing': 1.6
                            },
                          },
                          {'type': 'spacer'},
                          {
                            'type': 'text',
                            'content': '{{terminal}}',
                            'style': {'fontSize': 13, 'color': _ink},
                          },
                        ],
                      },
                      {
                        'type': 'linear',
                        'direction': 'horizontal',
                        'crossAxisAlignment': 'center',
                        'children': [
                          {
                            'type': 'text',
                            'content': 'Last approval',
                            'style': {'fontSize': 12, 'color': _muted},
                          },
                          {'type': 'spacer'},
                          {
                            'type': 'text',
                            'content': '{{lastApproval}}',
                            'style': {
                              'fontSize': 13,
                              'fontFamily': _mono,
                              'color': _ink
                            },
                          },
                        ],
                      },
                      {
                        'type': 'linear',
                        'direction': 'horizontal',
                        'crossAxisAlignment': 'center',
                        'children': [
                          {
                            'type': 'text',
                            'content': 'Tendered as',
                            'style': {'fontSize': 12, 'color': _muted},
                          },
                          {'type': 'spacer'},
                          {
                            'type': 'text',
                            'content': '{{lastMethod}}',
                            'style': {'fontSize': 13, 'color': _ink},
                          },
                        ],
                      },
                      {
                        'type': 'linear',
                        'direction': 'horizontal',
                        'crossAxisAlignment': 'center',
                        'children': [
                          {
                            'type': 'text',
                            'content': 'Round trip',
                            'style': {'fontSize': 12, 'color': _muted},
                          },
                          {'type': 'spacer'},
                          {
                            'type': 'text',
                            'content': '{{lastRoundTripLabel}}',
                            'style': {
                              'fontSize': 13,
                              'fontFamily': _mono,
                              'color': _muted
                            },
                          },
                        ],
                      },
                    ],
                  },
                },
                // The day so far. A till that shows only the ticket in front of
                // it is a demo; the person standing at one is also answering
                // "how are we doing today", and the shop already knows —
                // takings, tickets closed, average ticket, all totalled by the
                // server that took them.
                {
                  'type': 'container',
                  'padding': {'all': 16},
                  'decoration': {
                    'color': _surface,
                    'borderRadius': 12,
                    'border': {'color': _hair, 'width': 1},
                  },
                  'child': {
                    'type': 'linear',
                    'direction': 'vertical',
                    'gap': 10,
                    'children': [
                      {
                        'type': 'text',
                        'content': 'TODAY',
                        'style': {
                          'fontSize': 11,
                          'color': _muted,
                          'letterSpacing': 1.6
                        },
                      },
                      {
                        'type': 'linear',
                        'direction': 'horizontal',
                        'crossAxisAlignment': 'center',
                        'children': [
                          {
                            'type': 'text',
                            'content': 'Takings',
                            'style': {'fontSize': 12, 'color': _muted},
                          },
                          {'type': 'spacer'},
                          {
                            'type': 'text',
                            'content': '{{salesTotalLabel}}',
                            'style': {
                              'fontSize': 16,
                              'fontFamily': _mono,
                              'color': _ink
                            },
                          },
                        ],
                      },
                      {
                        'type': 'linear',
                        'direction': 'horizontal',
                        'crossAxisAlignment': 'center',
                        'children': [
                          {
                            'type': 'text',
                            'content': 'Tickets closed',
                            'style': {'fontSize': 12, 'color': _muted},
                          },
                          {'type': 'spacer'},
                          {
                            'type': 'text',
                            'content': '{{ticketsClosed}}',
                            'style': {
                              'fontSize': 13,
                              'fontFamily': _mono,
                              'color': _ink
                            },
                          },
                        ],
                      },
                      {
                        'type': 'linear',
                        'direction': 'horizontal',
                        'crossAxisAlignment': 'center',
                        'children': [
                          {
                            'type': 'text',
                            'content': 'Average ticket',
                            'style': {'fontSize': 12, 'color': _muted},
                          },
                          {'type': 'spacer'},
                          {
                            'type': 'text',
                            'content': '{{avgTicketLabel}}',
                            'style': {
                              'fontSize': 13,
                              'fontFamily': _mono,
                              'color': _muted
                            },
                          },
                        ],
                      },
                    ],
                  },
                },
                {'type': 'spacer'},
                {
                  'type': 'text',
                  'content': '{{notice}}',
                  'style': {'fontSize': 13, 'color': _warn},
                },
                {
                  'type': 'button',
                  'label': 'Terminal status',
                  'variant': 'text',
                  'onTap': {
                    'type': 'tool',
                    'tool': 'terminal.check',
                    'params': {}
                  },
                },
                {
                  'type': 'text',
                  'content':
                      'Card data and approval stay inside the terminal.',
                  'style': {'fontSize': 11, 'color': _muted},
                },
              ],
            },
          },
        },
      ],
    },
  },
};

// ---------------------------------------------------------------------------
// KDS — the kitchen screen, read from two metres away. No prices: the cook is
// not selling anything.
// ---------------------------------------------------------------------------
const Map<String, dynamic> kdsDefinition = {
  'type': 'page',
  'metadata': {'title': 'Kitchen Display'},
  // Spec §1.5.3 — top-level hook, not wrapped in `lifecycle`.
  'onInit': {'type': 'tool', 'tool': 'store.sync', 'params': {}},
  // A kitchen display hangs on a wall in a hot room and is read from two
  // metres away, so it wants the dark pair. Spec §1.2 `themeOverride` is the
  // place to say that, and this is that declaration — but MEASURED against
  // this runtime it is not applied: with the block below in place the screen
  // still resolves `surface` to #ffffff (the app's), not #141b23. Left here
  // because it is the correct authoring, and the screen does not depend on it
  // — it reads correctly on the app theme meanwhile.
  'themeOverride': {
    'color': {
      'surface': '#141b23',
      'onSurface': '#e6edf3',
      'surfaceVariant': '#0b1015',
      'onSurfaceVariant': '#7d8b9a',
      'outline': '#22303d',
      'warning': '#d29922',
    },
  },
  'state': {'initial': _initialState},
  'content': {
    'type': 'container',
    'decoration': {'color': _canvas},
    'padding': {'all': 22},
    'child': {
      'type': 'linear',
      'direction': 'vertical',
      'gap': 16,
      'children': [
        // The band a cook checks without stopping: how many are on, and how
        // long the one at the front has been waiting.
        {
          'type': 'linear',
          'direction': 'horizontal',
          'crossAxisAlignment': 'center',
          'children': [
            {
              'type': 'text',
              'content': 'KITCHEN',
              'style': {
                'fontSize': 13,
                'color': _muted,
                'letterSpacing': 2.0
              },
            },
            {
              'type': 'container',
              'padding': {'left': 14},
              'child': {
                'type': 'text',
                'content': '{{storeName}}',
                'style': {'fontSize': 13, 'color': _muted},
              },
            },
            {'type': 'spacer'},
            {
              'type': 'text',
              'content': 'OLDEST',
              'style': {
                'fontSize': 11,
                'color': _muted,
                'letterSpacing': 1.6
              },
            },
            {
              'type': 'container',
              'padding': {'left': 8, 'right': 22},
              'child': {
                'type': 'text',
                'content': '{{oldestWait}}',
                'style': {
                  'fontSize': 20,
                  'fontFamily': _mono,
                  'color': _ink
                },
              },
            },
            {
              'type': 'text',
              'content': '{{queueCount}} to make',
              'style': {
                'fontSize': 20,
                'fontFamily': _mono,
                'color': _ink
              },
            },
          ],
        },
        // Tickets as cards, two across. A row of text is a list to be scanned;
        // a card is a thing to be picked up, which is what a cook does with
        // it. The stripe down the left is the shop's service standard shown as
        // a colour — the screen renders the verdict, the server holds the rule.
        {
          'type': 'expanded',
          'child': {
            'type': 'grid',
            'items': '{{queue}}',
            'columns': 2,
            'rowGap': 12,
            'columnGap': 12,
            // Cell is about 560 wide on this wall display; the card needs
            // ~120 tall for a 30pt item name over a bump button.
            'itemAspectRatio': 4.6,
            'emptyMessage': 'All clear',
            'itemTemplate': {
              'type': 'container',
              'decoration': {
                'color': _surface,
                'borderRadius': 12,
                'border': {'color': _hair, 'width': 1},
              },
              'child': {
                'type': 'linear',
                'direction': 'horizontal',
                'crossAxisAlignment': 'stretch',
                'children': [
                  {
                    'type': 'box',
                    'width': 8,
                    'decoration': {'color': '{{item.tone}}'},
                  },
                  {
                    'type': 'expanded',
                    'child': {
                      'type': 'box',
                      'padding': {
                        'left': 16,
                        'right': 14,
                        'top': 14,
                        'bottom': 14
                      },
                      'child': {
                        'type': 'linear',
                        'direction': 'vertical',
                        'gap': 6,
                        'children': [
                          {
                            'type': 'linear',
                            'direction': 'horizontal',
                            'crossAxisAlignment': 'center',
                            'children': [
                              {
                                'type': 'text',
                                'content': '#{{item.id}}',
                                'style': {
                                  'fontSize': 14,
                                  'fontFamily': _mono,
                                  'color': _muted
                                },
                              },
                              {'type': 'spacer'},
                              {
                                'type': 'text',
                                'content': '{{item.waited}}',
                                'style': {
                                  'fontSize': 16,
                                  'fontFamily': _mono,
                                  'color': '{{item.tone}}'
                                },
                              },
                            ],
                          },
                          {
                            'type': 'linear',
                            'direction': 'horizontal',
                            'crossAxisAlignment': 'center',
                            'children': [
                              {
                                'type': 'expanded',
                                'child': {
                                  'type': 'text',
                                  'content': '{{item.item}}',
                                  'style': {
                                    'fontSize': 26,
                                    'fontWeight': 'bold',
                                    'color': _ink
                                  },
                                },
                              },
                              {
                                'type': 'button',
                                'label': 'Done',
                                'variant': 'filled',
                                // The cook bumps the ticket they finished, so
                                // the card carries its own id.
                                'onTap': {
                                  'type': 'tool',
                                  'tool': 'kitchen.done',
                                  'params': {'id': '{{item.id}}'},
                                },
                              },
                            ],
                          },
                        ],
                      },
                    },
                  },
                ],
              },
            },
          },
        },
        {
          'type': 'linear',
          'direction': 'horizontal',
          'crossAxisAlignment': 'center',
          'children': [
            {
              'type': 'text',
              'content': '{{notice}}',
              'style': {'fontSize': 13, 'color': _muted},
            },
            {'type': 'spacer'},
            {
              'type': 'button',
              'label': 'Bump oldest',
              'variant': 'outlined',
              'onTap': {'type': 'tool', 'tool': 'kitchen.done', 'params': {}},
            },
          ],
        },
      ],
    },
  },
};
