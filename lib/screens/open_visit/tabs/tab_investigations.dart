import 'dart:convert';

import 'package:flutter/material.dart';

import '../../../core/api/api_service.dart';
import '../widgets/radiology_tree_picker.dart';
import 'pick_item_models.dart';

class TabInvestigations extends StatefulWidget {
  final int visitId;
  final void Function(List<PickItemWithNotes>) onChanged;

  const TabInvestigations({
    super.key,
    required this.visitId,
    required this.onChanged,
  });

  @override
  State<TabInvestigations> createState() => _TabInvestigationsState();
}

class _TabInvestigationsState extends State<TabInvestigations>
    with TickerProviderStateMixin {
  late TabController _invTabController;

  final _invQ = TextEditingController();

  final List<PickItem> _imagingResults = [];
  final List<PickItem> _labsResults = [];

  final List<dynamic> _savedInvestigations = [];

  final Map<String, PickItem> _selected = {};
  final Map<String, TextEditingController> _notes = {};

  final Map<int, RadiologyPick> _radiologyPicks = {};

  @override
  void initState() {
    super.initState();
    _invTabController = TabController(length: 3, vsync: this);
    _loadSaved();
  }

  @override
  void dispose() {
    _invTabController.dispose();
    _invQ.dispose();
    for (final c in _notes.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _loadSaved() async {
    final res = await ApiService.get('/visit-medical-items/${widget.visitId}');
    if (res.statusCode != 200) return;

    final data = jsonDecode(res.body);
    if (data is! List) return;
    if (!mounted) return;

    setState(() {
      _savedInvestigations
        ..clear()
        ..addAll(data);

      _selected.clear();
      for (final c in _notes.values) {
        c.dispose();
      }
      _notes.clear();

      for (final row in data) {
        if (row is! Map) continue;

        final section = (row['section'] ?? '').toString();
        if (section != 'radiology' && section != 'labs') continue;
        final name = (row['name'] ?? '').toString();

        final rawId = row['itemId'] ?? row['id'] ?? 0;
        final id = (rawId is num)
            ? rawId.toInt()
            : int.tryParse('$rawId') ?? 0;

        if (section.isEmpty || id <= 0) continue;

        final pick = PickItem(id: id, name: name, section: section);
        _selected[pick.key] = pick;
        _notes[pick.key] =
            TextEditingController(text: (row['notes'] ?? '').toString());
      }

      _syncSelected();
    });
  }

  Future<void> _searchFromApi(String section, String q) async {
    final query = q.trim();
    if (query.isEmpty) {
      if (!mounted) return;
      setState(() {
        if (section == 'radiology') _imagingResults.clear();
        if (section == 'labs') _labsResults.clear();
      });
      return;
    }

    final qq = Uri.encodeQueryComponent(query);
    final res = await ApiService.get(
      '/medical-settings/$section/search?q=$qq&limit=50',
    );

    if (res.statusCode != 200) return;

    final body = jsonDecode(res.body);
    if (body is! List) return;

    final results = body
        .map((e) {
          final id = ((e['id'] as num?) ?? 0).toInt();
          final name = (e['name'] ?? '').toString();
          return PickItem(id: id, name: name, section: section);
        })
        .where((x) => x.id > 0)
        .toList();

    if (!mounted) return;

    setState(() {
      if (section == 'radiology') _imagingResults..clear()..addAll(results);
      if (section == 'labs') _labsResults..clear()..addAll(results);
    });
  }

  void _syncSelected() {
    final list = _selected.values.map((e) {
      return PickItemWithNotes(
        id: e.id,
        section: e.section,
        name: e.name,
        note: _notes[e.key]?.text ?? "",
      );
    }).toList();

    widget.onChanged(list);
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          flex: 4,
          child: _card(
            title: 'Investigations',
            icon: Icons.science_outlined,
            body: Column(
              children: [
                TabBar(
                  controller: _invTabController,
                  tabs: const [
                    Tab(text: 'Imaging'),
                    Tab(text: 'Labs'),
                    Tab(text: 'Saved'),
                  ],
                ),
                const Divider(height: 1),
                const SizedBox(height: 8),
                Expanded(
                  child: TabBarView(
                    controller: _invTabController,
                    children: [
                      Column(
                        children: [
                          _searchField(
                            _invQ,
                            'Search imaging...',
                            (v) => _searchFromApi('radiology', v),
                          ),
                          const SizedBox(height: 8),
                          Expanded(child: _resultList(_imagingResults)),
                        ],
                      ),
                      Column(
                        children: [
                          _searchField(
                            _invQ,
                            'Search labs...',
                            (v) => _searchFromApi('labs', v),
                          ),
                          const SizedBox(height: 8),
                          Expanded(child: _resultList(_labsResults)),
                        ],
                      ),
                      _savedList(),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          flex: 4,
          child: _card(
            title: 'Visit Summary',
            icon: Icons.check_circle_outline,
            body: Column(
              children: [
                Expanded(
                  child: _selected.isEmpty
                      ? const Center(
                          child: Text('No items selected',
                              style: TextStyle(color: Colors.grey)),
                        )
                      : ListView(
                          children: _selected.values.map((item) {
                            _notes.putIfAbsent(
                                item.key, () => TextEditingController());

                            return Container(
                              margin: const EdgeInsets.only(bottom: 8),
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: Theme.of(context)
                                      .dividerColor
                                      .withOpacity(0.3),
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(item.name,
                                            style: const TextStyle(
                                                fontWeight: FontWeight.bold)),
                                      ),
                                      IconButton(
                                        icon: const Icon(Icons.delete_outline),
                                        onPressed: () {
                                          setState(() {
                                            _notes[item.key]?.dispose();
                                            _notes.remove(item.key);
                                            _selected.remove(item.key);
                                            _syncSelected();
                                          });
                                        },
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 6),
                                  TextField(
                                    controller: _notes[item.key],
                                    maxLines: 2,
                                    onChanged: (_) => _syncSelected(),
                                    decoration: const InputDecoration(
                                      hintText: 'Add notes...',
                                      isDense: true,
                                      border: OutlineInputBorder(),
                                    ),
                                  ),
                                ],
                              ),
                            );
                          }).toList(),
                        ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _savedList() {
    final only = _savedInvestigations.where((e) {
      if (e is! Map) return false;
      return (e['section'] ?? '') == 'radiology';
    }).toList();

    if (only.isEmpty) {
      return const Center(
        child: Text('No saved investigations',
            style: TextStyle(color: Colors.grey)),
      );
    }

    return ListView.separated(
      itemCount: only.length,
      separatorBuilder: (_, __) => const Divider(height: 1),
      itemBuilder: (_, i) {
        final item = only[i] as Map;
        return ListTile(
          dense: true,
          title: Text(item['name'] ?? ''),
        );
      },
    );
  }

  Widget _resultList(List<PickItem> results) {
    if (results.isEmpty) {
      return const Center(
        child: Text('Type at least 2 letters to search',
            style: TextStyle(color: Colors.grey)),
      );
    }

    return ListView.separated(
      itemCount: results.length,
      separatorBuilder: (_, __) => const Divider(height: 1),
      itemBuilder: (_, i) {
        final item = results[i];
        final selected = _selected.containsKey(item.key);

        return ListTile(
          dense: true,
          title: Text(item.name),
          trailing: ElevatedButton(
            onPressed: selected
                ? null
                : () {
                    setState(() {
                      _selected[item.key] = item;
                      _syncSelected();
                    });
                  },
            child: const Text('+ ADD'),
          ),
        );
      },
    );
  }

  Widget _searchField(TextEditingController ctrl, String hint,
      void Function(String) onChange) {
    return TextField(
      controller: ctrl,
      onChanged: onChange,
      decoration: InputDecoration(
        hintText: hint,
        prefixIcon: const Icon(Icons.search),
        isDense: true,
        border: const OutlineInputBorder(),
      ),
    );
  }

  Widget _card(
      {required String title,
      required IconData icon,
      required Widget body}) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: Theme.of(context).dividerColor.withOpacity(0.25),
        ),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Icon(icon, size: 18),
              const SizedBox(width: 8),
              Expanded(
                child: Text(title,
                    style: const TextStyle(
                        fontWeight: FontWeight.w900, fontSize: 14)),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Expanded(child: body),
        ],
      ),
    );
  }
}
