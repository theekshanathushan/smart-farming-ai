import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:agri_ai/l10n/app_localizations.dart';
import '../../farm/presentation/farm_screen.dart';
import '../../market/data/market_provider.dart';
import '../../auth/providers/auth_provider.dart';
import '../providers/marketplace_controller.dart';

class AddHarvestScreen extends ConsumerStatefulWidget {
  const AddHarvestScreen({super.key});

  @override
  ConsumerState<AddHarvestScreen> createState() => _AddHarvestScreenState();
}

class _AddHarvestScreenState extends ConsumerState<AddHarvestScreen> {
  final _formKey = GlobalKey<FormState>();

  final _cropNameController = TextEditingController();
  final _quantityController = TextEditingController();
  final _priceController = TextEditingController();
  final _farmerNameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _descriptionController = TextEditingController();

  String _category = 'Vegetables';
  String _unit = 'kg';
  String _grade = 'Grade A';
  String _district = 'Dambulla';
  DateTime _harvestDate = DateTime.now();
  bool _isSubmitting = false;

  final List<String> _districts = [
    'Dambulla',
    'Matale',
    'Nuwara Eliya',
    'Kandy',
    'Badulla',
    'Kurunegala',
    'Anuradhapura',
    'Polonnaruwa',
    'Jaffna',
    'Puttalam',
    'Monaragala',
    'Hambantota',
    'Colombo / Pettah',
  ];

  final List<String> _categories = [
    'Vegetables',
    'Fruits',
    'Grains',
    'Spices',
    'Others',
  ];

  final List<String> _units = ['kg', 'bags', 'bunches', 'tons'];
  final List<String> _grades = ['Grade A', 'Grade B', 'Organic'];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final auth = ref.read(authProvider);
      if (auth.name != null && auth.name!.isNotEmpty) {
        _farmerNameController.text = auth.name!;
      }
      if (auth.phoneNumber != null && auth.phoneNumber!.isNotEmpty) {
        _phoneController.text = auth.phoneNumber!;
      }
    });
  }

  @override
  void dispose() {
    _cropNameController.dispose();
    _quantityController.dispose();
    _priceController.dispose();
    _farmerNameController.dispose();
    _phoneController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  void _submit() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isSubmitting = true);

    try {
      final qty = double.tryParse(_quantityController.text.trim()) ?? 0.0;
      final price = double.tryParse(_priceController.text.trim()) ?? 0.0;

      await ref.read(marketplaceProvider.notifier).createListing(
        cropName: _cropNameController.text.trim(),
        category: _category,
        quantity: qty,
        unit: _unit,
        pricePerUnit: price,
        grade: _grade,
        harvestDate: _harvestDate,
        district: _district,
        farmerName: _farmerNameController.text.trim().isEmpty ? 'Local Farmer' : _farmerNameController.text.trim(),
        farmerPhone: _phoneController.text.trim(),
        description: _descriptionController.text.trim().isEmpty ? null : _descriptionController.text.trim(),
      );

      if (mounted) {
        final l10n = AppLocalizations.of(context)!;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(l10n.listingCreatedSuccess),
            backgroundColor: Colors.green.shade700,
          ),
        );
        context.pop();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red.shade800),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final textColor = theme.colorScheme.onSurface;
    final subtextColor = theme.colorScheme.onSurfaceVariant;
    final labelStyle = theme.textTheme.titleSmall?.copyWith(
      fontWeight: FontWeight.w600,
      color: textColor,
    );
    final cropsAsync = ref.watch(cropsProvider);
    final marketPricesAsync = ref.watch(marketPricesProvider);

    // Find if there is a matching market price for suggestion
    String? marketSuggestion;
    final cropNameInput = _cropNameController.text.trim().toLowerCase();
    marketPricesAsync.whenData((prices) {
      for (final p in prices) {
        if (p.crop.toLowerCase().contains(cropNameInput) || cropNameInput.contains(p.crop.toLowerCase())) {
          marketSuggestion = p.retailPrice.toStringAsFixed(0);
          break;
        }
      }
    });

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text(l10n.addNewHarvest),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Quick autofill from registered crops
                cropsAsync.when(
                  data: (crops) {
                    if (crops.isEmpty) return const SizedBox.shrink();
                    return Container(
                      margin: const EdgeInsets.only(bottom: 20),
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: isDark
                            ? theme.colorScheme.primary.withValues(alpha: 0.12)
                            : Colors.green.shade50,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: isDark
                              ? theme.colorScheme.primary.withValues(alpha: 0.35)
                              : Colors.green.shade200,
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(
                                Icons.auto_awesome,
                                size: 18,
                                color: isDark
                                    ? theme.colorScheme.secondary
                                    : Colors.green.shade800,
                              ),
                              const SizedBox(width: 8),
                              Text(
                                'Select from your farm crops:',
                                style: theme.textTheme.labelLarge?.copyWith(
                                  fontWeight: FontWeight.w600,
                                  fontSize: 13,
                                  color: isDark
                                      ? theme.colorScheme.secondary
                                      : Colors.green.shade900,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            children: crops.map((c) {
                              return ActionChip(
                                label: Text(
                                  c.name,
                                  style: theme.textTheme.labelMedium?.copyWith(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: textColor,
                                  ),
                                ),
                                backgroundColor: isDark
                                    ? theme.colorScheme.surfaceContainer
                                    : theme.colorScheme.surface,
                                side: BorderSide(
                                  color: isDark
                                      ? Colors.white.withValues(alpha: 0.12)
                                      : theme.colorScheme.outline,
                                ),
                                onPressed: () {
                                  setState(() {
                                    _cropNameController.text = c.name;
                                  });
                                },
                              );
                            }).toList(),
                          ),
                        ],
                      ),
                    );
                  },
                  loading: () => const SizedBox.shrink(),
                  error: (_, __) => const SizedBox.shrink(),
                ),

                // Crop Name
                Text(l10n.cropName, style: labelStyle),
                const SizedBox(height: 6),
                TextFormField(
                  controller: _cropNameController,
                  style: theme.textTheme.bodyMedium?.copyWith(color: textColor),
                  decoration: InputDecoration(
                    hintText: l10n.cropNameHint,
                    prefixIcon: Icon(Icons.eco, color: theme.colorScheme.primary),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                  ),
                  validator: (v) => v == null || v.trim().isEmpty ? l10n.cropNameHint : null,
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: 16),

                // Category & Grade
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(l10n.filterCategory, style: labelStyle),
                          const SizedBox(height: 6),
                          DropdownButtonFormField<String>(
                            value: _category,
                            isExpanded: true,
                            dropdownColor: theme.colorScheme.surface,
                            style: theme.textTheme.bodyMedium?.copyWith(color: textColor),
                            decoration: const InputDecoration(contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 12)),
                            items: _categories.map((c) => DropdownMenuItem(value: c, child: Text(c, overflow: TextOverflow.ellipsis))).toList(),
                            onChanged: (v) => setState(() => _category = v!),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(l10n.qualityGrade, style: labelStyle),
                          const SizedBox(height: 6),
                          DropdownButtonFormField<String>(
                            value: _grade,
                            isExpanded: true,
                            dropdownColor: theme.colorScheme.surface,
                            style: theme.textTheme.bodyMedium?.copyWith(color: textColor),
                            decoration: const InputDecoration(contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 12)),
                            items: _grades.map((g) => DropdownMenuItem(value: g, child: Text(g, overflow: TextOverflow.ellipsis))).toList(),
                            onChanged: (v) => setState(() => _grade = v!),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                // Quantity & Unit
                Row(
                  children: [
                    Expanded(
                      flex: 2,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(l10n.quantity, style: labelStyle),
                          const SizedBox(height: 6),
                          TextFormField(
                            controller: _quantityController,
                            style: theme.textTheme.bodyMedium?.copyWith(color: textColor),
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                            decoration: InputDecoration(
                              hintText: 'e.g. 250',
                              prefixIcon: Icon(Icons.scale, color: subtextColor),
                              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
                            ),
                            validator: (v) {
                              if (v == null || v.trim().isEmpty) return 'Enter quantity';
                              if (double.tryParse(v) == null) return 'Invalid number';
                              return null;
                            },
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      flex: 1,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(l10n.unitLabel, style: labelStyle),
                          const SizedBox(height: 6),
                          DropdownButtonFormField<String>(
                            value: _unit,
                            isExpanded: true,
                            dropdownColor: theme.colorScheme.surface,
                            style: theme.textTheme.bodyMedium?.copyWith(color: textColor),
                            decoration: const InputDecoration(contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 12)),
                            items: _units.map((u) => DropdownMenuItem(value: u, child: Text(u, overflow: TextOverflow.ellipsis))).toList(),
                            onChanged: (v) => setState(() => _unit = v!),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                // Price Per Unit
                Text(l10n.pricePerUnitLabel, style: labelStyle),
                const SizedBox(height: 6),
                TextFormField(
                  controller: _priceController,
                  style: theme.textTheme.bodyMedium?.copyWith(color: textColor),
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(
                    hintText: 'e.g. 180',
                    prefixIcon: Icon(Icons.payments_outlined, color: theme.colorScheme.primary),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                    suffixText: 'LKR / $_unit',
                    suffixStyle: theme.textTheme.bodySmall?.copyWith(
                      color: subtextColor,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  validator: (v) {
                    if (v == null || v.trim().isEmpty) return 'Enter price';
                    if (double.tryParse(v) == null) return 'Invalid price';
                    return null;
                  },
                ),
                if (marketSuggestion != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    l10n.marketPriceSuggestion(marketSuggestion!),
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: theme.colorScheme.primary,
                    ),
                  ),
                ],
                const SizedBox(height: 16),

                // District / Location
                Text(l10n.districtLocation, style: labelStyle),
                const SizedBox(height: 6),
                DropdownButtonFormField<String>(
                  value: _district,
                  isExpanded: true,
                  dropdownColor: theme.colorScheme.surface,
                  style: theme.textTheme.bodyMedium?.copyWith(color: textColor),
                  decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.location_on, color: Colors.redAccent),
                    contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                  ),
                  items: _districts.map((d) => DropdownMenuItem(value: d, child: Text(d, overflow: TextOverflow.ellipsis))).toList(),
                  onChanged: (v) => setState(() => _district = v!),
                ),
                const SizedBox(height: 16),

                // Farmer Name & Contact Phone
                Text(l10n.farmerInfo, style: labelStyle),
                const SizedBox(height: 6),
                TextFormField(
                  controller: _farmerNameController,
                  style: theme.textTheme.bodyMedium?.copyWith(color: textColor),
                  decoration: InputDecoration(
                    hintText: 'Farmer Name',
                    prefixIcon: Icon(Icons.person, color: subtextColor),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                  ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _phoneController,
                  style: theme.textTheme.bodyMedium?.copyWith(color: textColor),
                  keyboardType: TextInputType.phone,
                  decoration: InputDecoration(
                    hintText: l10n.phoneNumber,
                    prefixIcon: Icon(Icons.phone, color: theme.colorScheme.primary),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                  ),
                  validator: (v) => v == null || v.trim().isEmpty ? l10n.enterPhoneValidation : null,
                ),
                const SizedBox(height: 16),

                // Description (Optional)
                Text(l10n.descriptionOptional, style: labelStyle),
                const SizedBox(height: 6),
                TextFormField(
                  controller: _descriptionController,
                  style: theme.textTheme.bodyMedium?.copyWith(color: textColor),
                  maxLines: 3,
                  decoration: InputDecoration(
                    hintText: l10n.descriptionHint,
                    contentPadding: const EdgeInsets.all(14),
                  ),
                ),
                const SizedBox(height: 32),

                // Submit Button
                ElevatedButton(
                  onPressed: _isSubmitting ? null : _submit,
                  style: ElevatedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 18),
                  ),
                  child: _isSubmitting
                      ? SizedBox(
                          height: 24,
                          width: 24,
                          child: CircularProgressIndicator(
                            color: theme.colorScheme.onPrimary,
                            strokeWidth: 2.5,
                          ),
                        )
                      : Text(l10n.publishListing),
                ),
                const SizedBox(height: 24),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
