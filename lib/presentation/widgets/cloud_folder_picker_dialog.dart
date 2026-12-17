import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../domain/models/cloud_account.dart';
import '../providers/app_providers.dart';

class CloudFolderPickerDialog extends ConsumerStatefulWidget {
  const CloudFolderPickerDialog({
    super.key,
    required this.account,
  });

  final CloudAccount account;

  @override
  ConsumerState<CloudFolderPickerDialog> createState() => _CloudFolderPickerDialogState();
}

class _CloudFolderPickerDialogState extends ConsumerState<CloudFolderPickerDialog> {
  final List<CloudFolder> _breadcrumbs = [];
  List<CloudFolder> _folders = [];
  bool _loading = true;
  bool _creating = false;
  String? _error;

  String get _rootName =>
      widget.account.provider == CloudProvider.googleDrive ? 'My Drive' : 'OneDrive';

  String get _currentParentId => _breadcrumbs.isEmpty ? '' : _breadcrumbs.last.id;

  String get _currentPathDisplay {
    if (_breadcrumbs.isEmpty) return _rootName;
    return '$_rootName / ${_breadcrumbs.map((b) => b.name).join(' / ')}';
  }

  @override
  void initState() {
    super.initState();
    _loadFolders();
  }

  Future<void> _loadFolders() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final list = await ref
          .read(swipeCleanProvider.notifier)
          .listCloudFolders(widget.account.provider, parentFolderId: _currentParentId);
      if (mounted) {
        setState(() {
          _folders = list;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = '$e';
          _loading = false;
        });
      }
    }
  }

  Future<void> _createNewFolder() async {
    final controller = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('New folder'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: 'Folder name',
            hintText: 'SwipeClean Backup',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, controller.text.trim()),
            child: const Text('Create'),
          ),
        ],
      ),
    );
    controller.dispose();

    if (name == null || name.isEmpty || !mounted) return;
    setState(() => _creating = true);
    try {
      final created = await ref.read(swipeCleanProvider.notifier).createCloudFolder(
            widget.account.provider,
            name: name,
            parentFolderId: _currentParentId,
          );
      if (!mounted) return;
      setState(() {
        _breadcrumbs.add(created);
        _creating = false;
      });
      await _loadFolders();
    } catch (e) {
      if (mounted) {
        setState(() => _creating = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not create folder: $e')),
        );
      }
    }
  }

  Future<void> _selectFolder({required String id, required String pathDisplay}) async {
    await ref.read(swipeCleanProvider.notifier).selectCloudFolder(
          widget.account.provider,
          folderId: id,
          folderPathName: pathDisplay,
        );
    if (mounted) {
      Navigator.of(context).pop(true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 28),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460, maxHeight: 580),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 12, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Choose ${widget.account.provider.label} folder',
                          style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          widget.account.email,
                          style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Create new folder',
                    onPressed: _creating ? null : _createNewFolder,
                    icon: const Icon(Icons.create_new_folder_outlined),
                  ),
                  IconButton(
                    tooltip: 'Refresh folders',
                    onPressed: _loading ? null : _loadFolders,
                    icon: const Icon(Icons.refresh_rounded),
                  ),
                ],
              ),
            ),
            SizedBox(
              height: 40,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                children: [
                  ActionChip(
                    label: Text(_rootName),
                    onPressed: _breadcrumbs.isEmpty
                        ? null
                        : () {
                            setState(() => _breadcrumbs.clear());
                            _loadFolders();
                          },
                  ),
                  for (var i = 0; i < _breadcrumbs.length; i++) ...[
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 4),
                      child: Icon(Icons.chevron_right_rounded, size: 18),
                    ),
                    ActionChip(
                      label: Text(_breadcrumbs[i].name),
                      onPressed: i == _breadcrumbs.length - 1
                          ? null
                          : () {
                              setState(() => _breadcrumbs.removeRange(i + 1, _breadcrumbs.length));
                              _loadFolders();
                            },
                    ),
                  ],
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _error != null
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  'Could not load folders.\n$_error',
                                  textAlign: TextAlign.center,
                                  style: theme.textTheme.bodySmall?.copyWith(color: scheme.error),
                                ),
                                const SizedBox(height: 12),
                                OutlinedButton(onPressed: _loadFolders, child: const Text('Retry')),
                              ],
                            ),
                          ),
                        )
                      : _folders.isEmpty
                          ? Center(
                              child: Padding(
                                padding: const EdgeInsets.all(24),
                                child: Text(
                                  'No subfolders here.\nTap "Use this folder" or create a new folder.',
                                  textAlign: TextAlign.center,
                                  style: theme.textTheme.bodySmall
                                      ?.copyWith(color: scheme.onSurfaceVariant),
                                ),
                              ),
                            )
                          : ListView.separated(
                              itemCount: _folders.length,
                              separatorBuilder: (_, __) => const Divider(height: 1),
                              itemBuilder: (context, index) {
                                final folder = _folders[index];
                                final targetPath = '$_currentPathDisplay / ${folder.name}';
                                return ListTile(
                                  leading: const Icon(Icons.folder_rounded),
                                  title: Text(
                                    folder.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  onTap: () {
                                    setState(() => _breadcrumbs.add(folder));
                                    _loadFolders();
                                  },
                                  trailing: TextButton(
                                    onPressed: () => _selectFolder(
                                      id: folder.id,
                                      pathDisplay: targetPath,
                                    ),
                                    child: const Text('Select'),
                                  ),
                                );
                              },
                            ),
            ),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Current: $_currentPathDisplay',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      TextButton(
                        onPressed: () => Navigator.of(context).pop(false),
                        child: const Text('Cancel'),
                      ),
                      const Spacer(),
                      FilledButton.icon(
                        onPressed: _creating
                            ? null
                            : () => _selectFolder(
                                  id: _currentParentId,
                                  pathDisplay: _currentPathDisplay,
                                ),
                        icon: const Icon(Icons.check_rounded, size: 18),
                        label: const Text('Use this folder'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
