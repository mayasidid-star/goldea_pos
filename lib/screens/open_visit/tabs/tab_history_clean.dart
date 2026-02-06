import 'package:flutter/material.dart';

import 'dart:convert';

import '../../../core/api/api_service.dart';
import '../../../data/api/medical_settings_api.dart';
import 'pick_item_models.dart';

class TabHistoryClean extends StatefulWidget {
  final int visitId;
  final void Function(List<PickItemWithNotes>) onChanged;

  const TabHistoryClean({
    super.key,
    required this.visitId,
    required this.onChanged,
  });

  @override
  State<TabHistoryClean> createState() => _TabHistoryCleanState();
}

class _TabHistoryCleanState extends State<TabHistoryClean>
    with TickerProviderStateMixin {
  late TabController _mhTabController;

  final _mhQ = TextEditingController();
  final _customCtrl = TextEditingController();

  final List<PickItem> _pmhResults = [];
  final List<PickItem> _pshResults = [];
  final List<PickItem> _clinicalResults = [];

  final Map<String, PickItem> _selected = {};
  final Map<String, TextEditingController> _notes = {};

  @override
  void initState() {
    super.initState();
    _mhTabController = TabController(length: 3, vsync: this);
    _mhTabController.addListener(_handleTabChanged);
    _loadSaved();
  }

  @override
  void dispose() {
    _mhTabController.removeListener(_handleTabChanged);
    _mhTabController.dispose();
    _mhQ.dispose();
    _customCtrl.dispose();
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
      _selected.clear();
      for (final c in _notes.values) {
        c.dispose();
      }
      _notes.clear();

      for (final row in data) {
        if (row is! Map) continue;

        final section = (row['section'] ?? '').toString();
        if (section == 'radiology' || section == 'labs') continue;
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

  Future<List<PickItem>> _searchFromApi(
    String apiSection,
    String q,
    String resultSection,
  ) async {
    final query = q.trim();
    if (query.isEmpty) {
      if (!mounted) return [];
      setState(() {
        if (resultSection == 'pmh') _pmhResults.clear();
        if (resultSection == 'psh') _pshResults.clear();
        if (resultSection == 'clinical') _clinicalResults.clear();
      });
      return [];
    }

    final allItems = await MedicalSettingsApi.getAll(apiSection);
    final results = allItems
        .where((e) => e.name.toLowerCase().contains(query.toLowerCase()))
        .map((e) => PickItem(id: e.id, name: e.name, section: resultSection))
        .where((x) => x.id > 0)
        .toList();

    if (!mounted) return [];

    setState(() {
      if (resultSection == 'pmh') _pmhResults..clear()..addAll(results);
      if (resultSection == 'psh') _pshResults..clear()..addAll(results);
      if (resultSection == 'clinical') _clinicalResults..clear()..addAll(results);
    });

    return results;
  }

  void _searchMedicalByCurrentTab(String q) {
    final i = _mhTabController.index;
    if (i == 0) _searchFromApi('pmh', q, 'pmh');
    if (i == 1) _searchFromApi('psh', q, 'psh');
    if (i == 2) _searchFromApi('clinical', q, 'clinical');
  }

  void _handleTabChanged() {
    if (_mhTabController.indexIsChanging) return;
    final query = _mhQ.text.trim();
    if (query.isNotEmpty) {
      _searchMedicalByCurrentTab(query);
    }
  }

  void _addCustomEntry() {
    final text = _customCtrl.text.trim();
    if (text.isEmpty) return;
    final section = _currentSection();
    final id = DateTime.now().millisecondsSinceEpoch;
    final item = PickItem(id: id, name: text, section: section);
    setState(() {
      _selected[item.key] = item;
      _notes[item.key] = TextEditingController();
      _customCtrl.clear();
      _syncSelected();
    });
  }

  String _currentSection() {
    final i = _mhTabController.index;
    if (i == 0) return 'pmh';
    if (i == 1) return 'psh';
    return 'clinical';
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
    return _card(
      title: 'Medical Data',
      icon: Icons.medical_services_outlined,
      body: Column(
        children: [
          _searchField(
            _mhQ,
            'Search in current tab...',
            (v) => _searchMedicalByCurrentTab(v),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _customCtrl,
                  decoration: const InputDecoration(
                    hintText: 'Add custom item...',
                    isDense: true,
                    border: OutlineInputBorder(),
                  ),
                  onSubmitted: (_) => _addCustomEntry(),
                ),
              ),
              const SizedBox(width: 8),
              ElevatedButton(
                onPressed: _addCustomEntry,
                child: const Text('Add'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          TabBar(
            controller: _mhTabController,
            tabs: const [
              Tab(text: 'PMH'),
              Tab(text: 'PSH'),
              Tab(text: 'Clinical'),
            ],
          ),
          const Divider(height: 1),
          const SizedBox(height: 8),
          Expanded(
            child: Row(
              children: [
                Expanded(
                  flex: 3,
                  child: TabBarView(
                    controller: _mhTabController,
                    children: [
                      _resultList(_pmhResults),
                      _resultList(_pshResults),
                      _resultList(_clinicalResults),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  flex: 2,
                  child: _selectedList(),
                ),
              ],
            ),
          ),
        ],
      ),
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

  Widget _selectedList() {
    if (_selected.isEmpty) {
      return const Center(
        child: Text('No items selected',
            style: TextStyle(color: Colors.grey)),
      );
    }

    final items = _selected.values.toList()
      ..sort((a, b) => a.section.compareTo(b.section));

    return ListView.separated(
      itemCount: items.length,
      separatorBuilder: (_, __) => const Divider(height: 1),
      itemBuilder: (_, i) {
        final item = items[i];
        _notes.putIfAbsent(item.key, () => TextEditingController());
        final noteCtrl = _notes[item.key]!;
        final label = item.section.toUpperCase();

        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '$label • ${item.name}',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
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
              TextField(
                controller: noteCtrl,
                maxLines: 2,
                decoration: const InputDecoration(
                  hintText: 'Add notes...',
                  isDense: true,
                  border: OutlineInputBorder(),
                ),
                onChanged: (_) => _syncSelected(),
              ),
            ],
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
