import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../api/profile_api.dart';
import '../../core/app_colors.dart';
import '../../core/app_text_styles.dart';
import '../../models/page_content.dart';

/// Renders a static/policy page. Tries to load fresh content
/// from the server (admin-managed); falls back to bundled text.
class StaticPageScreen extends ConsumerStatefulWidget {
  final StaticPage page;
  const StaticPageScreen({super.key, required this.page});

  @override
  ConsumerState<StaticPageScreen> createState() =>
      _StaticPageScreenState();
}

class _StaticPageScreenState extends ConsumerState<StaticPageScreen> {
  late String _content = widget.page.content;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final fresh = await ProfileApi.instance
          .fetchPageContent(widget.page.slug);
      if (fresh.trim().isNotEmpty) {
        setState(() => _content = fresh);
      }
    } catch (_) {
      // Offline — bundled fallback stays
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.page.title)),
      body: _loading
          ? const Center(
              child: CircularProgressIndicator(color: AppColors.primary),
            )
          : RefreshIndicator(
              color: AppColors.primary,
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: _buildContent(_content),
              ),
            ),
    );
  }

  /// Very light markdown-ish renderer: **bold** headings and paragraphs
  List<Widget> _buildContent(String raw) {
    final widgets = <Widget>[];
    final lines = raw.split('\n');
    for (final line in lines) {
      final t = line.trim();
      if (t.isEmpty) {
        widgets.add(const SizedBox(height: 12));
        continue;
      }
      if (t.startsWith('**') && t.endsWith('**')) {
        widgets.add(Padding(
          padding: const EdgeInsets.only(top: 8, bottom: 4),
          child: Text(
            t.replaceAll('**', ''),
            style: AppTextStyles.titleMedium,
          ),
        ));
      } else if (t.startsWith('- ')) {
        widgets.add(Padding(
          padding: const EdgeInsets.only(left: 8, bottom: 4),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('•  ',
                  style: TextStyle(color: AppColors.primary, fontSize: 13)),
              Expanded(
                child: Text(t.substring(2), style: AppTextStyles.bodyMedium),
              ),
            ],
          ),
        ));
      } else if (RegExp(r'^\d+\. ').hasMatch(t)) {
        widgets.add(Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 4),
          child: Text(t, style: AppTextStyles.bodyMedium),
        ));
      } else if (t.startsWith('astrobhushan.com')) {
        widgets.add(GestureDetector(
          onTap: () => _openUrl('https://astrobhushan.com/'),
          child: Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Text(
              t,
              style: AppTextStyles.bodyMedium.copyWith(
                color: AppColors.primary,
                fontWeight: FontWeight.w600,
                decoration: TextDecoration.underline,
              ),
            ),
          ),
        ));
      } else {
        widgets.add(Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Text(t, style: AppTextStyles.bodyMedium.copyWith(height: 1.5)),
        ));
      }
    }
    widgets.add(const SizedBox(height: 24));
    return widgets;
  }

  Future<void> _openUrl(String url) async {
    try {
      await launchUrl(Uri.parse(url),
          mode: LaunchMode.externalApplication);
    } catch (_) {}
  }
}
