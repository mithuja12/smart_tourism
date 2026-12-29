// photos.dart
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'hill_scene.dart';
import 'photo_list.dart';
import 'theme.dart';

export 'photo_list.dart';

/// A photo from Wikimedia Commons. Its licence asks us to name the author.
class Photo {
  final String title;
  final String author;
  final String license;
  final String page;

  const Photo(this.title, this.author, this.license, this.page);
}

const _icons = {
  'viewpoint': Icons.landscape_rounded,
  'lake': Icons.water_rounded,
  'waterfall': Icons.water_drop_rounded,
  'park': Icons.local_florist_rounded,
  'forest': Icons.forest_rounded,
  'cave': Icons.terrain_rounded,
  'temple': Icons.temple_hindu_rounded,
  'museum': Icons.museum_rounded,
};

/// Fills its space with the photo of a place, or drawn hills if there is none.
/// Decorative, because the name is always written next to it.
class PlacePhoto extends StatelessWidget {
  final String? slug;
  final String? category;

  /// Uses the full-size file, for photos wider than a card.
  final bool large;

  const PlacePhoto({
    super.key,
    required this.slug,
    this.category,
    this.large = false,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final icon = ClipRect(
      child: CustomPaint(
        painter: HillPainter(
          time: const AlwaysStoppedAnimation(0.2),
          dark: colors.isDark,
        ),
        child: Center(
          child: Icon(_icons[category] ?? Icons.landscape_rounded,
              size: 32, color: colors.text),
        ),
      ),
    );
    if (!photos.containsKey(slug)) return icon;
    return Image.asset(
      'assets/places/${large ? 'large' : 'small'}/$slug.jpg',
      filterQuality: FilterQuality.medium,
      fit: BoxFit.cover,
      width: double.infinity,
      height: double.infinity,
      excludeFromSemantics: true,
      errorBuilder: (_, _, _) => icon,
    );
  }
}

/// Names the author and opens the photo's page, which links to the licence.
class PhotoCredit extends StatelessWidget {
  final Photo photo;
  final bool showTitle;

  const PhotoCredit({super.key, required this.photo, this.showTitle = false});

  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment.centerLeft,
        child: TextButton(
          style: TextButton.styleFrom(
            padding: EdgeInsets.zero,
            foregroundColor: context.colors.muted,
            textStyle: Theme.of(context).textTheme.bodySmall,
          ),
          onPressed: () => launchUrl(Uri.parse(photo.page)),
          child: Text(
            '${showTitle ? photo.title : 'Photo'}: ${photo.author}, '
            '${photo.license}, cropped',
          ),
        ),
      );
}

Future<void> showPhotoCredits(BuildContext context) => showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Photo credits'),
        content: SizedBox(
          width: 560,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('From Wikimedia Commons. Select one to see the '
                    'original and its licence.'),
                for (final photo in photos.values)
                  PhotoCredit(photo: photo, showTitle: true),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    );
