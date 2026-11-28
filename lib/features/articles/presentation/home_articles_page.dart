import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../app_appearance.dart';
import '../../../core/localization/ui_text.dart';
import '../../religious_content/data/religious_controller.dart';
import '../data/home_article.dart';

class ArticleCover extends StatelessWidget {
  const ArticleCover({super.key, required this.article, this.height = 160});
  final HomeArticle article;
  final double height;

  @override
  Widget build(BuildContext context) {
    Widget fallback() => Image.asset(
      article.asset,
      fit: BoxFit.cover,
      width: double.infinity,
      height: height,
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: article.imageUrl?.isNotEmpty == true
          ? Image.network(
              article.imageUrl!,
              width: double.infinity,
              height: height,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => fallback(),
            )
          : fallback(),
    );
  }
}

void openHomeArticle(BuildContext context, HomeArticle article) =>
    Navigator.of(context).push<void>(
      MaterialPageRoute(builder: (_) => HomeArticlePage(article: article)),
    );

class HomeArticlesPage extends StatefulWidget {
  const HomeArticlesPage({super.key, required this.controller});
  final ReligiousController controller;
  @override
  State<HomeArticlesPage> createState() => _HomeArticlesPageState();
}

class _HomeArticlesPageState extends State<HomeArticlesPage> {
  String _query = '';
  String? _refreshError;

  Future<void> _refresh() async {
    await widget.controller.refreshManagedContent(silent: false, force: true);
    if (mounted) setState(() => _refreshError = widget.controller.updateError);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppPalette.of(context).background,
    appBar: AppBar(title: Text(context.homeLabel('مقالات ومعلومات'))),
    body: ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final articles = widget.controller.articles
            .where(
              (a) => '${a.title} ${a.summary} ${a.category}'
                  .toLowerCase()
                  .contains(_query.toLowerCase()),
            )
            .toList();
        return RefreshIndicator(
          onRefresh: _refresh,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(16),
            children: [
              TextField(
                decoration: InputDecoration(
                  prefixIcon: const Icon(Icons.search),
                  labelText: context.homeLabel('بحث'),
                  border: const OutlineInputBorder(),
                ),
                onChanged: (value) => setState(() => _query = value.trim()),
              ),
              const SizedBox(height: 16),
              if (_refreshError != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: Text(_refreshError!),
                ),
              if (articles.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 36),
                  child: Text(
                    context.homeLabel('لا توجد مقالات مطابقة حاليًا.'),
                    textAlign: TextAlign.center,
                  ),
                ),
              for (final article in articles)
                Card(
                  margin: const EdgeInsets.only(bottom: 16),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    key: ValueKey('article-${article.id}'),
                    onTap: () => openHomeArticle(context, article),
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          ArticleCover(article: article),
                          const SizedBox(height: 12),
                          Text(
                            article.category,
                            textDirection: TextDirection.rtl,
                            style: Theme.of(context).textTheme.labelLarge,
                          ),
                          const SizedBox(height: 6),
                          Text(
                            article.title,
                            textDirection: TextDirection.rtl,
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            article.summary,
                            textDirection: TextDirection.rtl,
                          ),
                          if (article.isDemo)
                            Padding(
                              padding: const EdgeInsets.only(top: 8),
                              child: Text(
                                context.homeLabel('محتوى تجريبي'),
                                style: Theme.of(context).textTheme.labelSmall,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    ),
  );
}

class HomeArticlePage extends StatelessWidget {
  const HomeArticlePage({super.key, required this.article});
  final HomeArticle article;

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppPalette.of(context).background,
    appBar: AppBar(title: Text(context.homeLabel('مقالات ومعلومات'))),
    body: SelectionArea(
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          ArticleCover(article: article, height: 200),
          const SizedBox(height: 20),
          Directionality(
            textDirection: TextDirection.rtl,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  article.category,
                  style: Theme.of(context).textTheme.labelLarge,
                ),
                const SizedBox(height: 8),
                Text(
                  article.title,
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: 12),
                Text(
                  article.author,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                if (article.isDemo)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Chip(label: Text(context.homeLabel('محتوى تجريبي'))),
                  ),
                const SizedBox(height: 16),
                Text(
                  article.summary,
                  style: Theme.of(
                    context,
                  ).textTheme.titleMedium?.copyWith(height: 1.7),
                ),
                const Divider(height: 32),
                for (final paragraph in article.body.split(RegExp(r'\n\s*\n')))
                  Padding(
                    padding: const EdgeInsets.only(bottom: 18),
                    child: Text(
                      paragraph,
                      style: Theme.of(
                        context,
                      ).textTheme.bodyLarge?.copyWith(height: 1.9),
                    ),
                  ),
                if (article.source?.isNotEmpty == true) ...[
                  const Divider(),
                  Text(
                    article.source!,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ],
            ),
          ),
          if (article.sourceUrl?.isNotEmpty == true)
            TextButton.icon(
              icon: const Icon(Icons.open_in_new),
              label: Text(context.homeLabel('رابط المصدر')),
              onPressed: () async {
                bool opened = false;
                try {
                  opened = await launchUrl(
                    Uri.parse(article.sourceUrl!),
                    mode: LaunchMode.externalApplication,
                  );
                } catch (_) {
                  /* Report below. */
                }
                if (!opened && context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(context.homeLabel('تعذّر فتح الرابط')),
                    ),
                  );
                }
              },
            ),
        ],
      ),
    ),
  );
}
