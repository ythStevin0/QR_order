import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../core/utils/food_visuals.dart';
import '../models/customer_models.dart';
import '../providers/customer_provider.dart';

class MealDetailScreen extends ConsumerStatefulWidget {
  final CustomerMenuItem item;

  const MealDetailScreen({super.key, required this.item});

  @override
  ConsumerState<MealDetailScreen> createState() => _MealDetailScreenState();
}

class _MealDetailScreenState extends ConsumerState<MealDetailScreen> {
  int _quantity = 1;
  final Set<String> _selectedOptions = {};
  final TextEditingController _customNoteController = TextEditingController();

  @override
  void dispose() {
    _customNoteController.dispose();
    super.dispose();
  }

  String _combinedNotes() {
    final parts = <String>[
      ..._selectedOptions,
      if (_customNoteController.text.trim().isNotEmpty)
        _customNoteController.text.trim(),
    ];
    return parts.join(', ');
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(customerProvider);
    final notifier = ref.read(customerProvider.notifier);
    final isFav = state.favoriteIds.contains(widget.item.id);
    final meta = FoodVisuals.forItem(
      name: widget.item.name,
      category: widget.item.category,
    );
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final softFill = isDark ? AppTheme.surfaceDark : AppTheme.inputFillLight;

    return MobileViewportFrame(
      child: Scaffold(
        backgroundColor: isDark ? AppTheme.darkBg : Colors.white,
        body: SafeArea(
          child: Column(
            children: [
              // Top bar matching photo
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    InkWell(
                      onTap: () => Navigator.of(context).pop(),
                      borderRadius: BorderRadius.circular(12),
                      child: Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(
                          color: softFill,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(Icons.arrow_back_ios_new_rounded, size: 16),
                      ),
                    ),
                    const Text(
                      'Detail Menu',
                      style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                    ),
                    InkWell(
                      onTap: () => notifier.toggleFavorite(widget.item.id),
                      borderRadius: BorderRadius.circular(12),
                      child: Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(
                          color: softFill,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(
                          isFav ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                          color: isFav ? Colors.red : Colors.grey.shade600,
                          size: 19,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(18, 6, 18, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Hero Dish Image
                      FoodImage(
                        imageUrl: widget.item.imageUrl,
                        name: widget.item.name,
                        category: widget.item.category,
                        width: double.infinity,
                        height: 205,
                        borderRadius: BorderRadius.circular(22),
                      ),
                      const SizedBox(height: 12),
                      // 3 small thumbnail previews matching photo
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: List.generate(3, (idx) {
                          return Container(
                            margin: const EdgeInsets.symmetric(horizontal: 6),
                            padding: const EdgeInsets.all(2),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: idx == 0
                                    ? AppTheme.primaryOrange
                                    : Colors.transparent,
                                width: 1.5,
                              ),
                            ),
                            child: FoodImage(
                              imageUrl: FoodVisuals.onboardingMosaicUrls[idx],
                              name: widget.item.name,
                              category: widget.item.category,
                              width: 52,
                              height: 52,
                              borderRadius: BorderRadius.circular(11),
                            ),
                          );
                        }),
                      ),
                      const SizedBox(height: 18),
                      // Title + Quantity Stepper
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Expanded(
                            child: Text(
                              widget.item.name,
                              style: const TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.w800,
                                height: 1.2,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          _StepperControl(
                            quantity: _quantity,
                            onDecrement: _quantity > 1
                                ? () => setState(() => _quantity -= 1)
                                : null,
                            onIncrement: () => setState(() => _quantity += 1),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      // 3 Meta Info Pills (Calories, Rating, Prep Time)
                      Row(
                        children: [
                          Expanded(
                            child: _MetaPill(
                              icon: Icons.local_fire_department_rounded,
                              iconColor: AppTheme.primaryOrange,
                              text: meta.calories,
                              fillColor: softFill,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: _MetaPill(
                              icon: Icons.star_rounded,
                              iconColor: const Color(0xFFF59E0B),
                              text: '${meta.rating}',
                              fillColor: softFill,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: _MetaPill(
                              icon: Icons.schedule_rounded,
                              iconColor: const Color(0xFF16A34A),
                              text: meta.prepTime,
                              fillColor: softFill,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 18),
                      const Text(
                        'Deskripsi',
                        style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        widget.item.description.isNotEmpty
                            ? widget.item.description
                            : 'Hidangan pilihan dimasak segar sesuai pesanan Anda.',
                        style: TextStyle(
                          fontSize: 13,
                          height: 1.45,
                          color: Colors.grey.shade600,
                        ),
                      ),
                      const SizedBox(height: 18),
                      const Text(
                        'Opsi Tambahan & Catatan',
                        style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 10),
                      ...meta.quickOptions.map((option) {
                        final selected = _selectedOptions.contains(option);
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: InkWell(
                            onTap: () {
                              setState(() {
                                if (selected) {
                                  _selectedOptions.remove(option);
                                } else {
                                  _selectedOptions.add(option);
                                }
                              });
                            },
                            borderRadius: BorderRadius.circular(14),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 12,
                              ),
                              decoration: BoxDecoration(
                                color: selected
                                    ? AppTheme.primaryOrangeLight
                                    : softFill,
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: selected
                                      ? AppTheme.primaryOrange
                                      : Colors.transparent,
                                ),
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    option,
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: selected
                                          ? FontWeight.w700
                                          : FontWeight.w600,
                                      color: selected
                                          ? AppTheme.primaryOrange
                                          : null,
                                    ),
                                  ),
                                  Icon(
                                    selected
                                        ? Icons.check_box_rounded
                                        : Icons.check_box_outline_blank_rounded,
                                    size: 20,
                                    color: selected
                                        ? AppTheme.primaryOrange
                                        : Colors.grey.shade500,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      }),
                      const SizedBox(height: 6),
                      TextField(
                        controller: _customNoteController,
                        decoration: InputDecoration(
                          hintText: 'Catatan khusus lainnya (opsional)...',
                          filled: true,
                          fillColor: softFill,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                            borderSide: BorderSide.none,
                          ),
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 12,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              // Bottom sticky summary bar matching photo
              Container(
                margin: const EdgeInsets.fromLTRB(16, 4, 16, 14),
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                decoration: BoxDecoration(
                  color: softFill,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'Total Harga',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: Colors.grey.shade600,
                          ),
                        ),
                        Text(
                          formatRupiah(widget.item.price * _quantity),
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                    const Spacer(),
                    ElevatedButton.icon(
                      onPressed: widget.item.isAvailable
                          ? () {
                              notifier.addToCart(
                                item: widget.item,
                                quantity: _quantity,
                                notes: _combinedNotes(),
                              );
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    '${widget.item.name} (x$_quantity) masuk ke keranjang',
                                  ),
                                  backgroundColor: AppTheme.primaryOrange,
                                ),
                              );
                              Navigator.of(context).pop();
                            }
                          : null,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.primaryOrange,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 18,
                          vertical: 13,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      icon: const Icon(Icons.shopping_cart_outlined, size: 18),
                      label: const Text(
                        'Tambah ke Keranjang',
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StepperControl extends StatelessWidget {
  final int quantity;
  final VoidCallback? onDecrement;
  final VoidCallback onIncrement;

  const _StepperControl({
    required this.quantity,
    required this.onDecrement,
    required this.onIncrement,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        InkWell(
          onTap: onDecrement,
          borderRadius: BorderRadius.circular(14),
          child: Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              color: onDecrement == null
                  ? Colors.grey.shade200
                  : AppTheme.inputFillLight,
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.remove_rounded,
              size: 16,
              color: onDecrement == null ? Colors.grey : AppTheme.darkCharcoal,
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: Text(
            '$quantity',
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
          ),
        ),
        InkWell(
          onTap: onIncrement,
          borderRadius: BorderRadius.circular(14),
          child: Container(
            width: 28,
            height: 28,
            decoration: const BoxDecoration(
              color: AppTheme.primaryOrange,
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.add_rounded,
              size: 16,
              color: Colors.white,
            ),
          ),
        ),
      ],
    );
  }
}

class _MetaPill extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String text;
  final Color fillColor;

  const _MetaPill({
    required this.icon,
    required this.iconColor,
    required this.text,
    required this.fillColor,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      decoration: BoxDecoration(
        color: fillColor,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 15, color: iconColor),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
