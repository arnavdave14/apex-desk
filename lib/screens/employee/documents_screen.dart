import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../theme/app_colors.dart';
import '../../theme/glass_styles.dart';
import '../../animations/fade_slide_transition.dart';
import '../../animations/hover_scale_wrapper.dart';
import '../../utils/firebase_stub.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:intl/intl.dart';
import 'package:project_office/utils/workspace_utils.dart';

class DocumentsScreen extends ConsumerStatefulWidget {
  final String? projectId;
  final String? projectName;

  const DocumentsScreen({super.key, this.projectId, this.projectName});

  @override
  ConsumerState<DocumentsScreen> createState() => _DocumentsScreenState();
}

class _DocumentsScreenState extends ConsumerState<DocumentsScreen> {
  String? _selectedCategory;
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  // Upload Document Dialog Modal
  void _showAddDocumentDialog() {
    final titleController = TextEditingController();
    String category = 'General';

    showWorkspaceDialog(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          title: Text(
            'Upload Document ${widget.projectName != null ? "for ${widget.projectName}" : ""}',
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: titleController,
                decoration: const InputDecoration(
                  labelText: 'Document Title',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<String>(
                initialValue: category,
                items:
                    [
                          'General',
                          'Company Policies',
                          'Payslips',
                          'Offer & ID',
                          'Tax & Forms',
                        ]
                        .map(
                          (cat) =>
                              DropdownMenuItem(value: cat, child: Text(cat)),
                        )
                        .toList(),
                onChanged: (val) {
                  if (val != null) category = val;
                },
                decoration: const InputDecoration(
                  labelText: 'Category',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () async {
                if (titleController.text.trim().isEmpty) return;

                final user = FirebaseAuth.instance.currentUser;

                // Save metadata to Firestore
                await FirebaseFirestore.instance.collection('documents').add({
                  'title': titleController.text.trim(),
                  'category': category,
                  'projectId': widget.projectId,
                  'uploadedBy': user.displayName ?? 'User',
                  'uploadedById': user.uid,
                  'uploadedAt': FieldValue.serverTimestamp(),
                  'size':
                      '1.2 MB', // Replace with real file size after file_picker
                  'fileUrl': '', // Replace with uploaded Firebase Storage URL
                  'fileType': 'pdf',
                });

                if (ctx.mounted) Navigator.pop(ctx);
              },
              child: const Text('Upload'),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final categories = [
      {
        'name': 'Company Policies',
        'icon': LucideIcons.bookOpen,
        'color': AppColors.primary,
      },
      {
        'name': 'Payslips',
        'icon': LucideIcons.banknote,
        'color': AppColors.success,
      },
      {
        'name': 'Offer & ID',
        'icon': LucideIcons.badgeAlert,
        'color': Colors.indigo,
      },
      {
        'name': 'Tax & Forms',
        'icon': LucideIcons.fileSpreadsheet,
        'color': AppColors.warning,
      },
    ];

    final currentUser = FirebaseAuth.instance.currentUser;

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header with Add Button
            FadeSlideTransition(
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    widget.projectName != null
                        ? "Documents - ${widget.projectName}"
                        : "My Documents",
                    style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: isDark ? Colors.white : AppColors.textPrimaryLight,
                    ),
                  ),
                  ElevatedButton.icon(
                    onPressed: _showAddDocumentDialog,
                    icon: const Icon(LucideIcons.plus, size: 18),
                    label: const Text("Add Document"),
                    style: ElevatedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 16,
                      ),
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 32),

            // Categories
            FadeSlideTransition(
              delay: const Duration(milliseconds: 100),
              child: GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 4,
                  crossAxisSpacing: 16,
                  mainAxisSpacing: 16,
                  childAspectRatio: 2.2,
                ),
                itemCount: categories.length,
                itemBuilder: (context, index) {
                  final cat = categories[index];
                  final color = cat['color'] as Color;
                  final isSelected = _selectedCategory == cat['name'];

                  return HoverScaleWrapper(
                    scaleOffset: 0.05,
                    child: GestureDetector(
                      onTap: () {
                        setState(() {
                          if (_selectedCategory == cat['name']) {
                            _selectedCategory = null;
                          } else {
                            _selectedCategory = cat['name'] as String;
                          }
                        });
                      },
                      child: Container(
                        padding: const EdgeInsets.all(16),
                        decoration: GlassStyles.containerDecoration(context)
                            .copyWith(
                              border: isSelected
                                  ? Border.all(color: color, width: 2)
                                  : null,
                            ),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: color.withValues(alpha: 0.1),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Icon(
                                cat['icon'] as IconData,
                                color: color,
                                size: 24,
                              ),
                            ),
                            const SizedBox(width: 16),
                            Expanded(
                              child: Text(
                                cat['name'] as String,
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: isDark
                                      ? Colors.white
                                      : AppColors.textPrimaryLight,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 32),

            // Documents List Container
            FadeSlideTransition(
              delay: const Duration(milliseconds: 200),
              child: Container(
                padding: const EdgeInsets.all(28),
                decoration: GlassStyles.containerDecoration(context),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          "Files",
                          style: Theme.of(context).textTheme.titleLarge
                              ?.copyWith(
                                fontWeight: FontWeight.bold,
                                color: isDark
                                    ? Colors.white
                                    : AppColors.textPrimaryLight,
                              ),
                        ),
                        SizedBox(
                          width: 250,
                          child: TextField(
                            controller: _searchController,
                            onChanged: (val) {
                              setState(() {
                                _searchQuery = val.toLowerCase();
                              });
                            },
                            decoration: InputDecoration(
                              hintText: "Search documents...",
                              prefixIcon: const Icon(
                                LucideIcons.search,
                                size: 18,
                              ),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 8,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 24),
                    // Table Header
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 8,
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            flex: 3,
                            child: Text(
                              "Document Name",
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                color: isDark ? Colors.white54 : Colors.black54,
                              ),
                            ),
                          ),
                          Expanded(
                            flex: 1,
                            child: Text(
                              "Type",
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                color: isDark ? Colors.white54 : Colors.black54,
                              ),
                            ),
                          ),
                          Expanded(
                            flex: 1,
                            child: Text(
                              "Size",
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                color: isDark ? Colors.white54 : Colors.black54,
                              ),
                            ),
                          ),
                          Expanded(
                            flex: 1,
                            child: Text(
                              "Date Modified",
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                color: isDark ? Colors.white54 : Colors.black54,
                              ),
                            ),
                          ),
                          const SizedBox(width: 80),
                        ],
                      ),
                    ),
                    const Divider(),

                    // Stream without complex composite query (Prevents Index Errors)
                    StreamBuilder<QuerySnapshot>(
                      stream: widget.projectId != null
                          ? FirebaseFirestore.instance
                                .collection('documents')
                                .where('projectId', isEqualTo: widget.projectId)
                                .snapshots()
                          : FirebaseFirestore.instance
                                .collection('documents')
                                .snapshots(),
                      builder: (context, snapshot) {
                        if (snapshot.connectionState ==
                            ConnectionState.waiting) {
                          return const Center(
                            child: Padding(
                              padding: EdgeInsets.all(32.0),
                              child: CircularProgressIndicator(),
                            ),
                          );
                        }
                        if (snapshot.hasError) {
                          return Center(
                            child: Padding(
                              padding: const EdgeInsets.all(32.0),
                              child: Text('Error: ${snapshot.error}'),
                            ),
                          );
                        }

                        List<QueryDocumentSnapshot> docs =
                            snapshot.data?.docs ?? [];

                        // 1. Client-Side Sorting by Upload Date
                        docs.sort((a, b) {
                          final aData = a.data();
                          final bData = b.data();
                          final aTime = aData['uploadedAt'] as Timestamp?;
                          final bTime = bData['uploadedAt'] as Timestamp?;
                          if (aTime == null && bTime == null) return 0;
                          if (aTime == null) return 1;
                          if (bTime == null) return -1;
                          return bTime.compareTo(aTime);
                        });

                        // 2. Client-Side Filtering (Search, Category & Global/Employee filter)
                        final filteredDocs = docs.where((doc) {
                          final data = doc.data();

                          // Check Project Scope
                          if (widget.projectId == null) {
                            final bool isGlobal = data['isGlobal'] == true;
                            final bool isMyDoc =
                                data['employeeId'] == currentUser.uid;
                            if (!isGlobal && !isMyDoc) return false;
                          }

                          // Check Category
                          if (_selectedCategory != null &&
                              data['category'] != _selectedCategory) {
                            return false;
                          }

                          // Check Search Query
                          if (_searchQuery.isNotEmpty) {
                            final title = (data['title'] ?? '')
                                .toString()
                                .toLowerCase();
                            if (!title.contains(_searchQuery)) return false;
                          }

                          return true;
                        }).toList();

                        if (filteredDocs.isEmpty) {
                          return const Center(
                            child: Padding(
                              padding: EdgeInsets.all(32.0),
                              child: Text(
                                'No documents found for this project.',
                              ),
                            ),
                          );
                        }

                        return Column(
                          children: filteredDocs
                              .map((doc) => _docRow(context, doc, isDark))
                              .toList(),
                        );
                      },
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _docRow(BuildContext context, QueryDocumentSnapshot doc, bool isDark) {
    final data = doc.data();
    final name = data['title'] ?? 'Unknown';
    final type = data['category'] ?? 'General';
    final size = data['size'] ?? '0 KB';
    final fileType = data['fileType'] ?? '';
    final uploadedAt = data['uploadedAt'] as Timestamp?;
    final date = uploadedAt != null
        ? DateFormat('dd MMM yyyy').format(uploadedAt.toDate())
        : 'N/A';
    final fileUrl = data['fileUrl'];

    IconData icon;
    Color color;
    if (fileType.contains('pdf')) {
      icon = LucideIcons.fileText;
      color = Colors.redAccent;
    } else if (fileType.contains('doc') || fileType.contains('docx')) {
      icon = LucideIcons.fileEdit;
      color = Colors.blue;
    } else {
      icon = LucideIcons.file;
      color = AppColors.primary;
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: isDark
            ? Colors.white.withValues(alpha: 0.02)
            : Colors.black.withValues(alpha: 0.01),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Expanded(
            flex: 3,
            child: Row(
              children: [
                Icon(icon, color: color, size: 20),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    name,
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      color: isDark ? Colors.white : AppColors.textPrimaryLight,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            flex: 1,
            child: Text(
              type,
              style: TextStyle(
                fontSize: 13,
                color: isDark ? Colors.white70 : Colors.black87,
              ),
            ),
          ),
          Expanded(
            flex: 1,
            child: Text(
              size,
              style: TextStyle(
                fontSize: 13,
                color: isDark ? Colors.white70 : Colors.black87,
              ),
            ),
          ),
          Expanded(
            flex: 1,
            child: Text(
              date,
              style: TextStyle(
                fontSize: 13,
                color: isDark ? Colors.white70 : Colors.black87,
              ),
            ),
          ),
          SizedBox(
            width: 80,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                IconButton(
                  icon: const Icon(LucideIcons.eye, size: 18),
                  onPressed: () async {
                    if (fileUrl != null &&
                        fileUrl.isNotEmpty &&
                        await canLaunchUrl(Uri.parse(fileUrl))) {
                      await launchUrl(Uri.parse(fileUrl));
                    }
                  },
                  tooltip: 'View',
                ),
                IconButton(
                  icon: const Icon(LucideIcons.download, size: 18),
                  onPressed: () async {
                    if (fileUrl != null &&
                        fileUrl.isNotEmpty &&
                        await canLaunchUrl(Uri.parse(fileUrl))) {
                      await launchUrl(
                        Uri.parse(fileUrl),
                        mode: LaunchMode.externalApplication,
                      );
                    }
                  },
                  tooltip: 'Download',
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
