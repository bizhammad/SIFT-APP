import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../api/backend.dart';
import '../../api/models.dart';
import '../../services/connectivity_service.dart';
import '../../services/library_repository.dart';
import '../../theme/sift_theme.dart';
import '../../widgets/ios.dart';
import '../../widgets/items/item_card.dart';
import '../../widgets/sift_ui.dart';
import 'item_detail_screen.dart';

/// Find a save by describing it.
///
/// Online it uses the server's search (meaning + keywords, across summaries,
/// transcripts, what's on screen and notes). Offline, or if that fails, it
/// searches the copy on this device.
class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});

  static Future<void> open(BuildContext context) {
    Haptics.selection();
    return Navigator.of(context).push(CupertinoPageRoute<void>(builder: (_) => const SearchScreen()));
  }

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final _query = TextEditingController();
  Timer? _debounce;
  List<SiftItem> _results = const [];
  bool _loading = false;
  bool _local = false;
  int _token = 0;

  @override
  void dispose() {
    _debounce?.cancel();
    _query.dispose();
    super.dispose();
  }

  void _changed(String q) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () => _search(q));
  }

  Future<void> _search(String raw) async {
    final q = raw.trim();
    final token = ++_token;
    if (q.isEmpty) {
      setState(() {
        _results = const [];
        _loading = false;
      });
      return;
    }
    final repo = LibraryRepository.instance;
    // instant on-device results first
    setState(() {
      _results = repo.searchLocal(q);
      _local = true;
      _loading = ConnectivityService.instance.online;
    });
    if (ConnectivityService.instance.offline) return;
    try {
      final remote = await Backend.api.search(q);
      if (token != _token || !mounted) return;
      setState(() {
        // prefer the on-device copy (it has offline edits)
        _results = [for (final r in remote) repo.byId(r.id) ?? r];
        _local = false;
      });
    } on ApiException catch (e) {
      if (e.isOffline) ConnectivityService.instance.reportOffline();
    } finally {
      if (token == _token && mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final q = _query.text.trim();
    return Scaffold(
      body: SiftBackdrop(
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 8, 16, 8),
                child: Row(
                  children: [
                    CupertinoButton(
                      padding: const EdgeInsets.all(8),
                      onPressed: () => Navigator.of(context).maybePop(),
                      child: const Icon(CupertinoIcons.chevron_back, color: SiftColors.goldDeep),
                    ),
                    Expanded(
                      child: CupertinoSearchTextField(
                        key: const ValueKey('search-field'),
                        controller: _query,
                        autofocus: true,
                        placeholder: 'Describe what you saved…',
                        onChanged: _changed,
                        onSubmitted: _search,
                        style: SiftText.bodyLg,
                      ),
                    ),
                  ],
                ),
              ),
              if (_loading) const LinearProgressIndicator(minHeight: 2, color: SiftColors.goldMid),
              if (q.isNotEmpty && _local && !_loading && ConnectivityService.instance.offline)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
                  child: Row(
                    children: [
                      const Icon(CupertinoIcons.wifi_slash, size: 14, color: SiftColors.textSecondary),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'Offline: searching what is saved on this device.',
                          style: SiftText.bodySm.copyWith(color: SiftColors.textSecondary),
                        ),
                      ),
                    ],
                  ),
                ),
              Expanded(
                child: q.isEmpty
                    ? ListView(
                        padding: const EdgeInsets.only(top: 48),
                        children: const [
                          EmptyState(
                            icon: CupertinoIcons.search,
                            title: 'Search your library',
                            message: 'Try what you remember: "pasta with lemon", "guy in a blue shirt '
                                'explaining budgets", or words from your notes.',
                          ),
                        ],
                      )
                    : _results.isEmpty && !_loading
                        ? ListView(
                            padding: const EdgeInsets.only(top: 48),
                            children: [
                              EmptyState(
                                icon: CupertinoIcons.doc_text_search,
                                title: 'No matches',
                                message: 'Nothing matched "$q". Try different words.',
                              ),
                            ],
                          )
                        : ListView.separated(
                            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                            padding: EdgeInsets.fromLTRB(
                                SiftSpace.md, 12, SiftSpace.md, 24 + MediaQuery.paddingOf(context).bottom),
                            itemCount: _results.length,
                            separatorBuilder: (_, _) => const SizedBox(height: 10),
                            itemBuilder: (context, i) => ItemListTile(
                              key: ValueKey('result-${_results[i].id}'),
                              item: _results[i],
                              onTap: () => ItemDetailScreen.open(context, _results[i]),
                            ),
                          ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
