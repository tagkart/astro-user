import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/app_colors.dart';
import '../../core/app_text_styles.dart';
import '../../models/video.dart';
import '../../providers/video_provider.dart';

/// Videos tab: Top 5 first, then every other video (infinite scroll).
/// Tapping a video opens it in the YouTube app.
class VideosScreen extends ConsumerStatefulWidget {
  const VideosScreen({super.key});

  @override
  ConsumerState<VideosScreen> createState() => _VideosScreenState();
}

class _VideosScreenState extends ConsumerState<VideosScreen> {
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
    Future.microtask(() => ref.read(videoProvider.notifier).fetch());
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scroll.hasClients) return;
    // Load the next page a little before the end
    if (_scroll.position.pixels >= _scroll.position.maxScrollExtent - 400) {
      ref.read(videoProvider.notifier).loadMore();
    }
  }

  Future<void> _open(VideoItem v) async {
    final uri = Uri.tryParse(v.videoUrl);
    if (uri == null) return;
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Could not open YouTube.'),
        backgroundColor: AppColors.danger,
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(videoProvider);

    ref.listen<VideoState>(videoProvider, (prev, next) {
      if (next.error != null && next.error != prev?.error) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(next.error!),
          backgroundColor: AppColors.danger,
        ));
        ref.read(videoProvider.notifier).clearError();
      }
    });

    final empty = state.top.isEmpty && state.items.isEmpty;

    return Scaffold(
      appBar: AppBar(title: const Text('Videos')),
      body: state.isLoading && empty
          ? const Center(
              child: CircularProgressIndicator(color: AppColors.primary))
          : RefreshIndicator(
              color: AppColors.primary,
              onRefresh: () => ref.read(videoProvider.notifier).fetch(),
              child: empty
                  ? ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      children: [
                        const SizedBox(height: 120),
                        const Icon(Icons.ondemand_video_rounded,
                            size: 56, color: AppColors.textSecondary),
                        const SizedBox(height: 14),
                        Center(
                            child: Text('No videos yet',
                                style: AppTextStyles.titleMedium)),
                        const SizedBox(height: 6),
                        Center(
                          child: Text('New videos will appear here.',
                              style: AppTextStyles.bodySmall),
                        ),
                      ],
                    )
                  : ListView(
                      controller: _scroll,
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                      children: [
                        if (state.top.isNotEmpty) ...[
                          _SectionTitle(
                              icon: Icons.local_fire_department_rounded,
                              text: 'Top ${state.top.length}'),
                          const SizedBox(height: 10),
                          for (var i = 0; i < state.top.length; i++)
                            _VideoCard(
                              video: state.top[i],
                              rank: i + 1,
                              onTap: () => _open(state.top[i]),
                            ),
                          const SizedBox(height: 8),
                        ],
                        if (state.items.isNotEmpty) ...[
                          const _SectionTitle(
                              icon: Icons.ondemand_video_rounded,
                              text: 'All Videos'),
                          const SizedBox(height: 10),
                          for (final v in state.items)
                            _VideoCard(video: v, onTap: () => _open(v)),
                        ],
                        if (state.isLoadingMore)
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 16),
                            child: Center(
                              child: SizedBox(
                                width: 24,
                                height: 24,
                                child: CircularProgressIndicator(
                                    strokeWidth: 2.5,
                                    color: AppColors.primary),
                              ),
                            ),
                          ),
                      ],
                    ),
            ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  final IconData icon;
  final String text;
  const _SectionTitle({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, color: AppColors.primary, size: 18),
        const SizedBox(width: 6),
        Text(text, style: AppTextStyles.titleMedium),
      ],
    );
  }
}

class _VideoCard extends StatelessWidget {
  final VideoItem video;
  final int? rank; // Top 5 position, or null
  final VoidCallback onTap;
  const _VideoCard({required this.video, this.rank, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Material(
        color: AppColors.cardBg,
        borderRadius: BorderRadius.circular(14),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AspectRatio(
                  aspectRatio: 16 / 9,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      CachedNetworkImage(
                        imageUrl: video.thumbnailUrl,
                        fit: BoxFit.cover,
                        placeholder: (_, __) =>
                            Container(color: AppColors.surfaceVariant),
                        errorWidget: (_, __, ___) => Container(
                          color: AppColors.surfaceVariant,
                          child: const Icon(Icons.ondemand_video_rounded,
                              size: 40, color: AppColors.textSecondary),
                        ),
                      ),
                      Center(
                        child: Container(
                          width: 52,
                          height: 52,
                          decoration: BoxDecoration(
                            color: Colors.black.withOpacity(0.55),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(Icons.play_arrow_rounded,
                              color: Colors.white, size: 34),
                        ),
                      ),
                      if (rank != null)
                        Positioned(
                          top: 8,
                          left: 8,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 9, vertical: 3),
                            decoration: BoxDecoration(
                              color: AppColors.primary,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              'TOP $rank',
                              style: const TextStyle(
                                fontFamily: 'Poppins',
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                  child: Text(
                    video.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.bodyMedium
                        .copyWith(fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
