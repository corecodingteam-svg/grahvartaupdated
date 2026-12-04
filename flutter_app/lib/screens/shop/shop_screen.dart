import 'dart:async';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import '../../services/shop_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_shimmer.dart';
import 'cart_screen.dart';
import 'orders_screen.dart';

/// Picture from the store, with a quiet placeholder while loading or on error.
class ShopImage extends StatelessWidget {
  final String? url;
  final BoxFit fit;
  const ShopImage(this.url, {super.key, this.fit = BoxFit.cover});

  @override
  Widget build(BuildContext context) {
    final ph = Container(color: context.clr.surfaceLight, alignment: Alignment.center, child: Icon(Icons.diamond_outlined, color: context.clr.txtMuted));
    if (url == null || url!.isEmpty) return ph;
    return CachedNetworkImage(imageUrl: url!, fit: fit, placeholder: (_, __) => ph, errorWidget: (_, __, ___) => ph);
  }
}

/// Cart icon with the item count; opens the cart.
class ShopCartButton extends StatelessWidget {
  const ShopCartButton({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: ShopService.cartCount,
      builder: (_, n, __) => IconButton(
        tooltip: 'Cart',
        onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const CartScreen())),
        icon: Badge(
          isLabelVisible: n > 0,
          label: Text(n > 99 ? '99+' : '$n'),
          backgroundColor: context.clr.accent,
          child: const Icon(Icons.shopping_bag_outlined),
        ),
      ),
    );
  }
}

/// The GrahVarta Store: categories, search and products.
class ShopScreen extends StatefulWidget {
  /// Open on this category (e.g. 'gemstones'); null shows everything.
  final String? categorySlug;
  const ShopScreen({super.key, this.categorySlug});

  @override
  State<ShopScreen> createState() => _ShopScreenState();
}

class _ShopScreenState extends State<ShopScreen> {
  List<Map<String, dynamic>> _categories = [];
  String? _slug;
  String _search = '';
  final _searchCtrl = TextEditingController();
  Timer? _debounce;

  final _items = <Map<String, dynamic>>[];
  int _page = 1, _totalPages = 1;
  bool _loading = true, _loadingMore = false;
  String? _error;
  int _requestId = 0;

  @override
  void initState() {
    super.initState();
    _slug = widget.categorySlug;
    ShopService.categories().then((c) {
      if (mounted) setState(() => _categories = c.where((x) => x['parentId'] == null).toList());
    }).catchError((_) {});
    ShopService.refreshCartCount();
    _load();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _load({bool more = false}) async {
    final id = ++_requestId;
    setState(() {
      if (more) {
        _loadingMore = true;
      } else {
        _loading = true;
        _error = null;
      }
    });
    try {
      final ids = _slug == null ? null : await ShopService.categoryIdsFor(_slug!);
      final page = more ? _page + 1 : 1;
      final r = await ShopService.products(categoryIds: ids, search: _search, page: page);
      if (!mounted || id != _requestId) return;
      setState(() {
        if (!more) _items.clear();
        _items.addAll(r.items);
        _page = page;
        _totalPages = r.totalPages;
      });
    } catch (e) {
      if (mounted && id == _requestId && !more) setState(() => _error = e.toString());
    } finally {
      if (mounted && id == _requestId) {
        setState(() {
          _loading = false;
          _loadingMore = false;
        });
      }
    }
  }

  void _onSearch(String v) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), () {
      if (v.trim() == _search) return;
      _search = v.trim();
      _load();
    });
  }

  String get _title {
    if (_slug == null) return 'GrahVarta Store';
    return _categories.where((c) => c['slug'] == _slug).firstOrNull?['name']?.toString() ?? 'GrahVarta Store';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_title),
        actions: [
          IconButton(
            tooltip: 'My orders',
            icon: const Icon(Icons.receipt_long_outlined),
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ShopOrdersScreen())),
          ),
          const ShopCartButton(),
        ],
      ),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
          child: TextField(
            controller: _searchCtrl,
            onChanged: _onSearch,
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              hintText: 'Search gemstones, havan kits…',
              prefixIcon: const Icon(Icons.search),
              isDense: true,
              suffixIcon: _searchCtrl.text.isEmpty
                  ? null
                  : IconButton(
                      icon: const Icon(Icons.close),
                      onPressed: () {
                        _searchCtrl.clear();
                        _onSearch('');
                        setState(() {});
                      }),
            ),
          ),
        ),
        if (_categories.isNotEmpty)
          SizedBox(
            height: 46,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              children: [
                for (final c in [null, ..._categories])
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: ChoiceChip(
                      label: Text(c == null ? 'All' : c['name'].toString()),
                      selected: _slug == c?['slug'],
                      selectedColor: context.clr.accent.withValues(alpha: 0.15),
                      labelStyle: TextStyle(color: _slug == c?['slug'] ? context.clr.accent : context.clr.txtSecondary, fontWeight: FontWeight.w600),
                      onSelected: (_) {
                        if (_slug == c?['slug']) return;
                        setState(() => _slug = c?['slug']?.toString());
                        _load();
                      },
                    ),
                  ),
              ],
            ),
          ),
        Expanded(child: _body()),
      ]),
    );
  }

  Widget _body() {
    if (_loading) return const ShimmerSkeleton.list();
    if (_error != null) {
      return ShopMessage(icon: Icons.cloud_off_rounded, text: _error!, action: 'Retry', onAction: _load);
    }
    if (_items.isEmpty) {
      return ShopMessage(icon: Icons.search_off_rounded, text: _search.isEmpty ? 'No products here yet' : 'Nothing found for "$_search"');
    }
    return RefreshIndicator(
      onRefresh: () => _load(),
      child: NotificationListener<ScrollNotification>(
        onNotification: (n) {
          if (n.metrics.pixels > n.metrics.maxScrollExtent - 400 && !_loadingMore && _page < _totalPages) _load(more: true);
          return false;
        },
        child: GridView.builder(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent: 220, mainAxisSpacing: 12, crossAxisSpacing: 12, mainAxisExtent: ShopProductCard.extentFor(context)),
          itemCount: _items.length + (_loadingMore ? 1 : 0),
          itemBuilder: (_, i) {
            if (i >= _items.length) return const Center(child: CircularProgressIndicator(strokeWidth: 2));
            return ShopProductCard(product: _items[i]);
          },
        ),
      ),
    );
  }
}

/// Product tile used in the store grid.
class ShopProductCard extends StatelessWidget {
  final Map<String, dynamic> product;
  const ShopProductCard({super.key, required this.product});

  /// Grid tile height: the square image plus name (2 lines) and price lines, sized for the
  /// current text scale so nothing is cut off with larger accessibility text.
  static double extentFor(BuildContext context) {
    const maxExtent = 220.0, spacing = 12.0, sidePadding = 32.0;
    final usable = MediaQuery.sizeOf(context).width - sidePadding;
    final cols = (usable / (maxExtent + spacing)).ceil();
    final tile = (usable - spacing * (cols - 1)) / cols;
    final sc = MediaQuery.textScalerOf(context);
    return tile + 18 + sc.scale(AppFontSize.secondary) * 1.25 * 2 + 6 + sc.scale(AppFontSize.body) * 1.5 + sc.scale(AppFontSize.caption) * 1.5 + 2;
  }

  @override
  Widget build(BuildContext context) {
    final p = product;
    final price = ShopService.toNum(p['basePrice']);
    final mrp = p['compareAtPrice'] == null ? null : ShopService.toNum(p['compareAtPrice']);
    final many = ((p['variantCount'] as num?) ?? 0) > 1;
    final outOfStock = p['availableCount'] != null && (p['availableCount'] as num) <= 0;
    return Material(
      color: context.clr.card,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ShopProductScreen(slug: p['slug'].toString()))),
        child: Container(
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), border: Border.all(color: context.clr.border)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            AspectRatio(
              aspectRatio: 1,
              child: Stack(fit: StackFit.expand, children: [
                ShopImage(ShopService.productImage(p)),
                if (outOfStock)
                  Positioned(
                    left: 8,
                    top: 8,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.6), borderRadius: BorderRadius.circular(8)),
                      child: const Text('Out of stock', style: TextStyle(color: Colors.white, fontSize: AppFontSize.micro, fontWeight: FontWeight.w600)),
                    ),
                  ),
              ]),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(10, 8, 10, 10), // keep in step with extentFor()
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(p['name'].toString(), maxLines: 2, overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: context.clr.txtPrimary, fontWeight: FontWeight.w600, fontSize: AppFontSize.secondary, height: 1.25)),
                  const Spacer(),
                  Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 6, children: [
                    Text('${many ? 'From ' : ''}${ShopService.rupees(price)}', style: TextStyle(color: context.clr.accent, fontWeight: FontWeight.w700, fontSize: AppFontSize.body)),
                    if (mrp != null && mrp > price)
                      Text(ShopService.rupees(mrp), style: TextStyle(color: context.clr.txtMuted, fontSize: AppFontSize.caption, decoration: TextDecoration.lineThrough)),
                  ]),
                ]),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

/// One product: pictures, options (e.g. weight in ratti), stock, add to cart / buy now.
class ShopProductScreen extends StatefulWidget {
  final String slug;
  const ShopProductScreen({super.key, required this.slug});

  @override
  State<ShopProductScreen> createState() => _ShopProductScreenState();
}

class _ShopProductScreenState extends State<ShopProductScreen> {
  Map<String, dynamic>? _p;
  String? _error;
  Map<String, dynamic>? _variant;
  int _qty = 1;
  int _photo = 0;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final p = await ShopService.product(widget.slug);
      final variants = (p['variants'] as List? ?? []).map((v) => Map<String, dynamic>.from(v as Map)).toList();
      // Start on the default option if it is in stock, else the first one in stock
      final start = variants.where((v) => v['isDefault'] == true && ShopService.variantStock(v) > 0).firstOrNull ??
          variants.where((v) => ShopService.variantStock(v) > 0).firstOrNull ??
          variants.firstOrNull;
      if (mounted) {
        setState(() {
          _p = p;
          _variant = start;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
  }

  List<Map<String, dynamic>> get _variants => (_p?['variants'] as List? ?? []).map((v) => Map<String, dynamic>.from(v as Map)).toList();

  int get _stock => _variant == null ? 0 : ShopService.variantStock(_variant!);

  Future<void> _add({required bool buyNow}) async {
    final v = _variant;
    if (v == null || _busy) return;
    setState(() => _busy = true);
    try {
      await ShopService.addToCart(v['id'].toString(), _qty);
      if (!mounted) return;
      if (buyNow) {
        Navigator.push(context, MaterialPageRoute(builder: (_) => const CheckoutScreen()));
      } else {
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: const Text('Added to cart'),
          // A snackbar with an action stays until dismissed unless told otherwise
          persist: false,
          duration: const Duration(seconds: 3),
          action: SnackBarAction(label: 'View cart', onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const CartScreen()))),
        ));
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = _p;
    return Scaffold(
      appBar: AppBar(title: Text(p?['name']?.toString() ?? ''), actions: const [ShopCartButton()]),
      body: _error != null
          ? ShopMessage(icon: Icons.cloud_off_rounded, text: _error!, action: 'Retry', onAction: _load)
          : p == null
              ? const ShimmerSkeleton.detail()
              : _details(p),
      bottomNavigationBar: p == null ? null : _actions(),
    );
  }

  Widget _details(Map<String, dynamic> p) {
    final photos = ShopService.productImages(p);
    final v = _variant;
    final price = ShopService.toNum(v?['price'] ?? p['basePrice']);
    final mrpRaw = v != null ? v['compareAtPrice'] : p['compareAtPrice'];
    final mrp = mrpRaw == null ? null : ShopService.toNum(mrpRaw);
    final variants = _variants;
    final brand = p['brand'] is Map ? (p['brand'] as Map)['name']?.toString() : null;
    return ListView(padding: EdgeInsets.zero, children: [
      AspectRatio(
        aspectRatio: 1,
        child: Stack(children: [
          PageView.builder(
            itemCount: photos.isEmpty ? 1 : photos.length,
            onPageChanged: (i) => setState(() => _photo = i),
            itemBuilder: (_, i) => ShopImage(photos.isEmpty ? null : photos[i], fit: BoxFit.contain),
          ),
          if (photos.length > 1)
            Positioned(
              bottom: 12,
              left: 0,
              right: 0,
              child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                for (var i = 0; i < photos.length; i++)
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    width: i == _photo ? 18 : 7,
                    height: 7,
                    decoration: BoxDecoration(color: i == _photo ? context.clr.accent : context.clr.border, borderRadius: BorderRadius.circular(4)),
                  ),
              ]),
            ),
        ]),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (brand != null && brand.isNotEmpty) Text(brand.toUpperCase(), style: TextStyle(color: context.clr.txtMuted, fontSize: AppFontSize.caption, letterSpacing: 1, fontWeight: FontWeight.w600)),
          Text(p['name'].toString(), style: TextStyle(color: context.clr.txtPrimary, fontSize: AppFontSize.section, fontWeight: FontWeight.w700, height: 1.25)),
          const SizedBox(height: 10),
          Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text(ShopService.rupees(price), style: TextStyle(color: context.clr.accent, fontSize: AppFontSize.price, fontWeight: FontWeight.w700)),
            if (mrp != null && mrp > price) ...[
              const SizedBox(width: 8),
              Padding(
                padding: const EdgeInsets.only(bottom: 3),
                child: Text(ShopService.rupees(mrp), style: TextStyle(color: context.clr.txtMuted, fontSize: AppFontSize.body, decoration: TextDecoration.lineThrough)),
              ),
              const SizedBox(width: 8),
              Padding(
                padding: const EdgeInsets.only(bottom: 3),
                child: Text('${(((mrp - price) / mrp) * 100).round()}% off', style: TextStyle(color: context.clr.success, fontSize: AppFontSize.secondary, fontWeight: FontWeight.w700)),
              ),
            ],
          ]),
          const SizedBox(height: 4),
          Text(
            _stock <= 0 ? 'Out of stock' : _stock <= 5 ? 'Only $_stock left' : 'In stock',
            style: TextStyle(color: _stock <= 0 ? context.clr.error : _stock <= 5 ? context.clr.accentAlt : context.clr.success, fontSize: AppFontSize.secondary, fontWeight: FontWeight.w600),
          ),
          if (variants.length > 1) ...[
            const SizedBox(height: 18),
            Text(_optionTitle(variants.first), style: TextStyle(color: context.clr.txtPrimary, fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final opt in variants)
                ChoiceChip(
                  label: Text(ShopService.variantLabel(opt)),
                  selected: _variant?['id'] == opt['id'],
                  selectedColor: context.clr.accent.withValues(alpha: 0.15),
                  labelStyle: TextStyle(
                    color: ShopService.variantStock(opt) <= 0 ? context.clr.txtMuted : (_variant?['id'] == opt['id'] ? context.clr.accent : context.clr.txtPrimary),
                    fontWeight: FontWeight.w600,
                    decoration: ShopService.variantStock(opt) <= 0 ? TextDecoration.lineThrough : null,
                  ),
                  onSelected: (_) => setState(() {
                    _variant = opt;
                    _qty = 1;
                  }),
                ),
            ]),
          ],
          if (_stock > 0) ...[
            const SizedBox(height: 18),
            Row(children: [
              Text('Quantity', style: TextStyle(color: context.clr.txtPrimary, fontWeight: FontWeight.w700)),
              const Spacer(),
              QuantityStepper(value: _qty, max: _stock.clamp(1, 10), onChanged: (q) => setState(() => _qty = q)),
            ]),
          ],
          const SizedBox(height: 18),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: context.clr.success.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(12)),
            child: Row(children: [
              Icon(Icons.local_shipping_outlined, color: context.clr.success, size: 20),
              const SizedBox(width: 10),
              Expanded(child: Text('Free delivery · Cash on Delivery available', style: TextStyle(color: context.clr.txtSecondary, fontSize: AppFontSize.secondary))),
            ]),
          ),
          if ((p['description']?.toString() ?? '').trim().isNotEmpty) ...[
            const SizedBox(height: 20),
            Text('About this product', style: TextStyle(color: context.clr.txtPrimary, fontWeight: FontWeight.w700, fontSize: AppFontSize.large)),
            const SizedBox(height: 8),
            Text(p['description'].toString().trim(), style: TextStyle(color: context.clr.txtSecondary, fontSize: AppFontSize.body, height: 1.55)),
          ],
        ]),
      ),
    ]);
  }

  String _optionTitle(Map<String, dynamic> v) {
    final links = v['attributeValues'] as List? ?? [];
    if (links.isEmpty) return 'Options';
    final names = links.map((l) => ((l as Map)['attributeValue'] as Map?)?['attribute']?['name']?.toString()).whereType<String>().toSet();
    return names.isEmpty ? 'Options' : names.join(' · ');
  }

  Widget _actions() {
    final can = _variant != null && _stock > 0 && !_busy;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
        child: Row(children: [
          Expanded(
            child: OutlinedButton(
              style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(50), side: BorderSide(color: context.clr.accent), foregroundColor: context.clr.accent),
              onPressed: can ? () => _add(buyNow: false) : null,
              child: Text(_stock <= 0 && _variant != null ? 'Out of stock' : 'Add to Cart', style: const TextStyle(fontWeight: FontWeight.w700)),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: ElevatedButton(
              style: ElevatedButton.styleFrom(minimumSize: const Size.fromHeight(50), backgroundColor: context.clr.accent, foregroundColor: context.clr.onAccent),
              onPressed: can ? () => _add(buyNow: true) : null,
              child: _busy
                  ? SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: context.clr.onAccent))
                  : const Text('Buy Now', style: TextStyle(fontWeight: FontWeight.w700)),
            ),
          ),
        ]),
      ),
    );
  }
}

/// − n + control.
class QuantityStepper extends StatelessWidget {
  final int value;
  final int max;
  final ValueChanged<int> onChanged;
  final bool enabled;
  const QuantityStepper({super.key, required this.value, required this.max, required this.onChanged, this.enabled = true});

  @override
  Widget build(BuildContext context) {
    Widget btn(IconData icon, bool on, VoidCallback f) => InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: on && enabled ? f : null,
          child: Padding(padding: const EdgeInsets.all(6), child: Icon(icon, size: 18, color: on && enabled ? context.clr.accent : context.clr.txtMuted)),
        );
    return Container(
      decoration: BoxDecoration(border: Border.all(color: context.clr.border), borderRadius: BorderRadius.circular(10)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        btn(Icons.remove, value > 1, () => onChanged(value - 1)),
        SizedBox(width: 28, child: Text('$value', textAlign: TextAlign.center, style: TextStyle(color: context.clr.txtPrimary, fontWeight: FontWeight.w700))),
        btn(Icons.add, value < max, () => onChanged(value + 1)),
      ]),
    );
  }
}
