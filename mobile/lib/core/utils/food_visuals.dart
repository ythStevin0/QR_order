import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

class FoodVisualMeta {
  final String imageUrl;
  final String prepTime;
  final double rating;
  final String calories;
  final IconData icon;
  final List<String> quickOptions;

  const FoodVisualMeta({
    required this.imageUrl,
    required this.prepTime,
    required this.rating,
    required this.calories,
    required this.icon,
    required this.quickOptions,
  });
}

class FoodVisuals {
  static const List<String> onboardingMosaicUrls = [
    'https://images.unsplash.com/photo-1585032226651-759b368d7246?auto=format&fit=crop&w=300&q=75',
    'https://images.unsplash.com/photo-1569718212165-3a8278d5f624?auto=format&fit=crop&w=300&q=75',
    'https://images.unsplash.com/photo-1563245372-f21724e3856d?auto=format&fit=crop&w=300&q=75',
    'https://images.unsplash.com/photo-1496116218417-1a781b1c416c?auto=format&fit=crop&w=300&q=75',
    'https://images.unsplash.com/photo-1626804475297-41608ea09aeb?auto=format&fit=crop&w=300&q=75',
    'https://images.unsplash.com/photo-1513558161293-cdaf765ed2fd?auto=format&fit=crop&w=300&q=75',
    'https://images.unsplash.com/photo-1544145945-f90425340c7e?auto=format&fit=crop&w=300&q=75',
    'https://images.unsplash.com/photo-1551024709-8f23befc6f87?auto=format&fit=crop&w=300&q=75',
    'https://images.unsplash.com/photo-1534422298391-e4f8c172dddb?auto=format&fit=crop&w=300&q=75',
  ];

  static FoodVisualMeta forItem({
    required String name,
    required String category,
  }) {
    final lowerName = name.toLowerCase();
    final lowerCat = category.toLowerCase();

    if (lowerName.contains('hompimpa')) {
      return const FoodVisualMeta(
        imageUrl: 'https://images.unsplash.com/photo-1585032226651-759b368d7246?auto=format&fit=crop&w=600&q=80',
        prepTime: '10-15 mnt',
        rating: 4.9,
        calories: '430 kkal',
        icon: Icons.ramen_dining_rounded,
        quickOptions: [
          'Level 1 (Pedas Ringan)',
          'Level 2 (Pedas Sedang)',
          'Level 3 (Pedas Mantap)',
          'Pisah Sambal',
          'Tanpa Bawang Goreng',
        ],
      );
    }
    if (lowerName.contains('suit')) {
      return const FoodVisualMeta(
        imageUrl: 'https://images.unsplash.com/photo-1612929633738-8fe44f7ec841?auto=format&fit=crop&w=600&q=80',
        prepTime: '8-12 mnt',
        rating: 4.8,
        calories: '390 kkal',
        icon: Icons.ramen_dining_rounded,
        quickOptions: [
          'Gurih Original',
          'Ekstra Pangsit',
          'Tanpa Daun Bawang',
        ],
      );
    }
    if (lowerName.contains('gacoan')) {
      return const FoodVisualMeta(
        imageUrl: 'https://images.unsplash.com/photo-1569718212165-3a8278d5f624?auto=format&fit=crop&w=600&q=80',
        prepTime: '10-15 mnt',
        rating: 4.9,
        calories: '450 kkal',
        icon: Icons.ramen_dining_rounded,
        quickOptions: [
          'Level 1 (Pedas Ringan)',
          'Level 2 (Pedas Sedang)',
          'Level 3 (Pedas Mantap)',
          'Pisah Sambal',
          'Tanpa Bawang Goreng',
        ],
      );
    }
    if (lowerName.contains('pangsit')) {
      return const FoodVisualMeta(
        imageUrl: 'https://images.unsplash.com/photo-1563245372-f21724e3856d?auto=format&fit=crop&w=600&q=80',
        prepTime: '8-10 mnt',
        rating: 4.9,
        calories: '280 kkal',
        icon: Icons.bakery_dining_rounded,
        quickOptions: ['Saus Dipisah', 'Sajikan Hangat', 'Ekstra Saus Bangkok'],
      );
    }
    if (lowerName.contains('udang keju')) {
      return const FoodVisualMeta(
        imageUrl: 'https://images.unsplash.com/photo-1534422298391-e4f8c172dddb?auto=format&fit=crop&w=600&q=80',
        prepTime: '10-12 mnt',
        rating: 4.9,
        calories: '320 kkal',
        icon: Icons.lunch_dining_rounded,
        quickOptions: ['Saus Dipisah', 'Sajikan Hangat', 'Ekstra Saus Mayo'],
      );
    }
    if (lowerName.contains('siomay')) {
      return const FoodVisualMeta(
        imageUrl: 'https://images.unsplash.com/photo-1496116218417-1a781b1c416c?auto=format&fit=crop&w=600&q=80',
        prepTime: '8-10 mnt',
        rating: 4.8,
        calories: '240 kkal',
        icon: Icons.rice_bowl_rounded,
        quickOptions: ['Saus Dipisah', 'Sajikan Hangat', 'Ekstra Saus Bangkok'],
      );
    }
    if (lowerName.contains('gobak')) {
      return const FoodVisualMeta(
        imageUrl: 'https://images.unsplash.com/photo-1513558161293-cdaf765ed2fd?auto=format&fit=crop&w=600&q=80',
        prepTime: '3-5 mnt',
        rating: 4.8,
        calories: '180 kkal',
        icon: Icons.local_drink_rounded,
        quickOptions: ['Es Sedikit (Less Ice)', 'Es Normal', 'Manis Sedang'],
      );
    }
    if (lowerName.contains('petak')) {
      return const FoodVisualMeta(
        imageUrl: 'https://images.unsplash.com/photo-1551024709-8f23befc6f87?auto=format&fit=crop&w=600&q=80',
        prepTime: '3-5 mnt',
        rating: 4.7,
        calories: '150 kkal',
        icon: Icons.local_drink_rounded,
        quickOptions: ['Es Sedikit (Less Ice)', 'Es Normal', 'Manis Sedang'],
      );
    }
    if (lowerName.contains('teh')) {
      return const FoodVisualMeta(
        imageUrl: 'https://images.unsplash.com/photo-1556679343-c7306c1976bc?auto=format&fit=crop&w=600&q=80',
        prepTime: '2-4 mnt',
        rating: 4.8,
        calories: '90 kkal',
        icon: Icons.emoji_food_beverage_rounded,
        quickOptions: ['Es Sedikit (Less Ice)', 'Es Normal', 'Tawar / Tanpa Gula'],
      );
    }
    if (lowerName.contains('mineral') || lowerCat.contains('minuman')) {
      return const FoodVisualMeta(
        imageUrl: 'https://images.unsplash.com/photo-1548839140-29a749e1cf4d?auto=format&fit=crop&w=600&q=80',
        prepTime: '1-2 mnt',
        rating: 4.9,
        calories: '0 kkal',
        icon: Icons.water_drop_rounded,
        quickOptions: ['Dingin', 'Suhu Ruang'],
      );
    }
    if (lowerCat.contains('dimsum')) {
      return const FoodVisualMeta(
        imageUrl: 'https://images.unsplash.com/photo-1563245372-f21724e3856d?auto=format&fit=crop&w=600&q=80',
        prepTime: '8-12 mnt',
        rating: 4.8,
        calories: '260 kkal',
        icon: Icons.tapas_rounded,
        quickOptions: ['Saus Dipisah', 'Sajikan Hangat', 'Ekstra Saus Bangkok'],
      );
    }
    return const FoodVisualMeta(
      imageUrl: 'https://images.unsplash.com/photo-1569718212165-3a8278d5f624?auto=format&fit=crop&w=600&q=80',
      prepTime: '10-15 mnt',
      rating: 4.8,
      calories: '400 kkal',
      icon: Icons.restaurant_rounded,
      quickOptions: [
        'Level 1 (Pedas Ringan)',
        'Level 2 (Pedas Sedang)',
        'Level 3 (Pedas Mantap)',
        'Pisah Sambal',
      ],
    );
  }

  static String categoryThumbnail(String category) {
    final lower = category.toLowerCase();
    if (lower.contains('mie')) {
      return 'https://images.unsplash.com/photo-1569718212165-3a8278d5f624?auto=format&fit=crop&w=300&q=75';
    }
    if (lower.contains('dimsum') || lower.contains('camilan')) {
      return 'https://images.unsplash.com/photo-1563245372-f21724e3856d?auto=format&fit=crop&w=300&q=75';
    }
    if (lower.contains('minuman')) {
      return 'https://images.unsplash.com/photo-1513558161293-cdaf765ed2fd?auto=format&fit=crop&w=300&q=75';
    }
    return 'https://images.unsplash.com/photo-1585032226651-759b368d7246?auto=format&fit=crop&w=300&q=75';
  }
}

class FoodImage extends StatelessWidget {
  final String? imageUrl;
  final String name;
  final String category;
  final double? width;
  final double? height;
  final BorderRadius borderRadius;
  final bool isCircle;

  const FoodImage({
    super.key,
    this.imageUrl,
    required this.name,
    required this.category,
    this.width,
    this.height,
    this.borderRadius = const BorderRadius.all(Radius.circular(14)),
    this.isCircle = false,
  });

  @override
  Widget build(BuildContext context) {
    final meta = FoodVisuals.forItem(name: name, category: category);
    final url = (imageUrl != null && imageUrl!.trim().isNotEmpty)
        ? imageUrl!.trim()
        : meta.imageUrl;

    final fallback = Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        shape: isCircle ? BoxShape.circle : BoxShape.rectangle,
        borderRadius: isCircle ? null : borderRadius,
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFFFEDE0), Color(0xFFFFD8BD)],
        ),
      ),
      child: Center(
        child: Icon(
          meta.icon,
          color: AppTheme.primaryOrange,
          size: (width != null && width! < 70) ? 26 : 38,
        ),
      ),
    );

    final image = Image.network(
      url,
      width: width,
      height: height,
      fit: BoxFit.cover,
      frameBuilder: (context, child, frame, wasSynchronouslyLoaded) {
        if (wasSynchronouslyLoaded || frame != null) return child;
        return fallback;
      },
      errorBuilder: (context, error, stackTrace) => fallback,
    );

    if (isCircle) {
      return ClipOval(child: image);
    }
    return ClipRRect(
      borderRadius: borderRadius,
      child: image,
    );
  }
}
