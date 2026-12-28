import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import '../../theme/app_theme.dart';
import 'tools_common.dart';

/// Blog articles (grahvarta.com, the same list as the website's /blog).
class BlogArticle {
  final String slug, title, category, excerpt, image, date;
  final List<String> body;
  const BlogArticle({required this.slug, required this.title, required this.category, required this.excerpt, required this.image, required this.date, required this.body});

  factory BlogArticle.fromJson(Map m) => BlogArticle(
        slug: toolText(m['slug']),
        title: toolText(m['title']),
        category: toolText(m['category']),
        excerpt: toolText(m['excerpt']),
        image: toolText(m['image']),
        date: toolText(m['publishedDate']),
        body: toolStrings(m['body']),
      );

  String get prettyDate {
    final d = DateTime.tryParse(date);
    if (d == null) return date;
    const m = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    return '${d.day} ${m[d.month - 1]} ${d.year}';
  }

  int get readMinutes => (body.join(' ').split(RegExp(r'\s+')).length / 200).ceil().clamp(1, 60);
}

class BlogListScreen extends StatefulWidget {
  const BlogListScreen({super.key});
  @override
  State<BlogListScreen> createState() => _BlogListScreenState();
}

class _BlogListScreenState extends State<BlogListScreen> {
  List<BlogArticle>? _all;
  bool _loading = true;
  String _cat = 'All';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final d = await ToolsApi.get('blog');
      final list = [for (final a in (d['articles'] as List? ?? const [])) if (a is Map) BlogArticle.fromJson(a)]
          .where((a) => a.title.isNotEmpty && a.body.isNotEmpty)
          .toList()
        ..sort((a, b) => b.date.compareTo(a.date));
      if (mounted) setState(() => _all = list);
    } catch (_) {
      if (mounted) setState(() => _all = null);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final all = _all;
    final cats = ['All', ...{for (final a in all ?? const <BlogArticle>[]) if (a.category.isNotEmpty) a.category}];
    final shown = (all ?? const <BlogArticle>[]).where((a) => _cat == 'All' || a.category == _cat).toList();
    return ToolScaffold(title: 'Astrology Blog', children: [
      ToolIntro(icon: Icons.menu_book_rounded, color: context.clr.mystic, text: 'Articles on Vedic astrology, tarot, numerology, Vastu and more.'),
      if (_loading)
        const Padding(padding: EdgeInsets.symmetric(vertical: 60), child: Center(child: CircularProgressIndicator()))
      else if (all == null || all.isEmpty)
        ToolUnavailable(message: 'Articles couldn’t be loaded right now. Please try again in a little while.', onRetry: _load)
      else ...[
        SizedBox(
          height: 38,
          child: ListView(scrollDirection: Axis.horizontal, children: [
            for (final c in cats)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ToolChoice<String>(options: [(c, c)], value: _cat, onChanged: (v) => setState(() => _cat = v)),
              ),
          ]),
        ),
        const SizedBox(height: 12),
        for (final a in shown) ...[
          _ArticleTile(article: a, onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => BlogArticleScreen(article: a, all: all)))),
          const SizedBox(height: 10),
        ],
      ],
    ]);
  }
}

class _ArticleTile extends StatelessWidget {
  final BlogArticle article;
  final VoidCallback onTap;
  const _ArticleTile({required this.article, required this.onTap});

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: ToolCard(
          padding: const EdgeInsets.all(10),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: _BlogImage(url: article.image, width: 92, height: 78),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(article.category.toUpperCase(),
                    style: TextStyle(color: context.clr.accent, fontSize: AppFontSize.micro, fontWeight: FontWeight.w700, letterSpacing: 0.5)),
                const SizedBox(height: 3),
                Text(article.title, maxLines: 2, overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: context.clr.txtPrimary, fontSize: AppFontSize.body, fontWeight: FontWeight.w700, height: 1.3)),
                const SizedBox(height: 4),
                Text('${article.prettyDate} · ${article.readMinutes} min read', style: TextStyle(color: context.clr.txtMuted, fontSize: AppFontSize.micro)),
              ]),
            ),
          ]),
        ),
      );
}

class _BlogImage extends StatelessWidget {
  final String url;
  final double? width;
  final double height;
  const _BlogImage({required this.url, this.width, required this.height});

  @override
  Widget build(BuildContext context) {
    final ph = Container(width: width, height: height, color: context.clr.surfaceLight, child: Icon(Icons.auto_stories_rounded, color: context.clr.txtMuted));
    if (url.isEmpty) return ph;
    return CachedNetworkImage(imageUrl: url, width: width, height: height, fit: BoxFit.cover, placeholder: (_, __) => ph, errorWidget: (_, __, ___) => ph);
  }
}

class BlogArticleScreen extends StatelessWidget {
  final BlogArticle article;
  final List<BlogArticle> all;
  const BlogArticleScreen({super.key, required this.article, this.all = const []});

  @override
  Widget build(BuildContext context) {
    final related = all.where((a) => a.slug != article.slug && a.category == article.category).take(3).toList();
    return ToolScaffold(title: article.category.isEmpty ? 'Article' : article.category, children: [
      ClipRRect(borderRadius: BorderRadius.circular(16), child: _BlogImage(url: article.image, height: 190, width: double.infinity)),
      const SizedBox(height: 14),
      Text(article.title, style: TextStyle(color: context.clr.txtPrimary, fontSize: 21, fontWeight: FontWeight.w800, height: 1.3)),
      const SizedBox(height: 6),
      Text('${article.prettyDate} · ${article.readMinutes} min read', style: TextStyle(color: context.clr.txtMuted, fontSize: AppFontSize.caption)),
      const SizedBox(height: 14),
      for (final p in article.body)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Text(p, style: TextStyle(color: context.clr.txtSecondary, fontSize: AppFontSize.body, height: 1.6)),
        ),
      const SizedBox(height: 6),
      const TalkToAstrologerButton(filled: true),
      if (related.isNotEmpty) ...[
        const SizedBox(height: 22),
        Text('More on ${article.category}', style: TextStyle(color: context.clr.txtPrimary, fontSize: AppFontSize.body, fontWeight: FontWeight.w700)),
        const SizedBox(height: 10),
        for (final a in related) ...[
          _ArticleTile(
            article: a,
            onTap: () => Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => BlogArticleScreen(article: a, all: all))),
          ),
          const SizedBox(height: 10),
        ],
      ],
    ]);
  }
}
