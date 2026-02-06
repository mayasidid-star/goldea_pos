import 'dart:convert';

import 'package:flutter/material.dart';

import '../../../core/api/api_service.dart';
import '../widgets/section_card.dart';
import 'pick_item_models.dart';

class TabAssessment extends StatefulWidget {
  final int visitId;
  final void Function(List<PickItemWithNotes>) onDiagnosisChanged;
  final TextEditingController medicationsCtrl;

  const TabAssessment({
    super.key,
    required this.visitId,
    required this.onDiagnosisChanged,
    required this.medicationsCtrl,
  });

  @override
  State<TabAssessment> createState() => _TabAssessmentState();
}

class _TabAssessmentState extends State<TabAssessment> {
  final TextEditingController _q = TextEditingController();

  List<DiagnosisItem> _results = [];
  final Map<int, DiagnosisItem> _selected = {};
  final Map<int, TextEditingController> _notes = {};

  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _loadSaved();
  }

  @override
  void dispose() {
    _q.dispose();
    for (final c in _notes.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _loadSaved() async {
    final res =
        await ApiService.get('/visit-medical-items/${widget.visitId}');
    if (res.statusCode != 200) return;

    final data = jsonDecode(res.body);
    if (data is! List) return;

    for (final row in data) {
      if (row['section'] != 'diagnosis') continue;

      final id = (row['itemId'] as num).toInt();
      final name = (row['name'] ?? '').toString();
      final note = (row['notes'] ?? '').toString();

      final item = DiagnosisItem(id: id, name: name);
      _selected[id] = item;
      _notes[id] = TextEditingController(text: note);
    }

    _sync();
    if (mounted) setState(() {});
  }

  Future<void> _search(String q) async {
    final query = q.trim();
    if (query.isEmpty) {
      setState(() => _results.clear());
      return;
    }

    setState(() => _loading = true);
    try {
      final res = await ApiService.get(
        '/medical-settings/diagnosis/search?q=$query&limit=50',
      );

      if (res.statusCode != 200) return;

      final body = jsonDecode(res.body);
      if (body is! List) return;

      final list = body.map((e) {
        return DiagnosisItem(
          id: (e['id'] as num).toInt(),
          name: (e['name'] ?? '').toString(),
        );
      }).toList();

      if (!mounted) return;
      setState(() {
        _results = list;
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _sync() {
    final list = _selected.values.map((e) {
      return PickItemWithNotes(
        id: e.id,
        name: e.name,
        section: 'diagnosis',
        note: _notes[e.id]?.text ?? '',
      );
    }).toList();

    widget.onDiagnosisChanged(list);
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        children: [
          // ================== DIAGNOSIS ==================
          SizedBox(
            height: 420,
            child: Row(
              children: [
                // LEFT: Search
                Expanded(
                  flex: 2,
                  child: SectionCard(
                    title: 'Diagnosis Search',
                    icon: Icons.search,
                    children: [
                      TextField(
                        controller: _q,
                        onChanged: _search,
                        decoration: const InputDecoration(
                          prefixIcon: Icon(Icons.search),
                          hintText: 'Search diagnosis...',
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 8),
                      if (_loading) const LinearProgressIndicator(minHeight: 2),
                      const SizedBox(height: 8),
                      SizedBox(
                        height: 260,
                        child: _results.isEmpty
                            ? const Center(
                                child: Text('Type to search diagnosis'))
                            : ListView.builder(
                                itemCount: _results.length,
                                itemBuilder: (_, i) {
                                  final it = _results[i];
                                  final selected = _selected.containsKey(it.id);

                                  return ListTile(
                                    title: Text(it.name),
                                    trailing: IconButton(
                                      icon: Icon(
                                        selected
                                            ? Icons.check_circle
                                            : Icons.add_circle_outline,
                                        color: selected ? Colors.green : null,
                                      ),
                                      onPressed: selected
                                          ? null
                                          : () {
                                              setState(() {
                                                _selected[it.id] = it;
                                                _notes[it.id] =
                                                    TextEditingController();
                                                _sync();
                                              });
                                            },
                                    ),
                                  );
                                },
                              ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(width: 12),

                // RIGHT: Selected
                Expanded(
                  flex: 3,
                  child: SectionCard(
                    title: 'Selected Diagnosis',
                    icon: Icons.medical_services,
                    children: [
                      if (_selected.isEmpty)
                        const Padding(
                          padding: EdgeInsets.all(24),
                          child: Center(child: Text('No diagnosis selected')),
                        )
                      else
                        Column(
                          children: _selected.values.map((item) {
                            return Card(
                              child: ListTile(
                                title: Text(item.name,
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w700)),
                                subtitle:
                                    (_notes[item.id]?.text.isNotEmpty ?? false)
                                        ? Text(
                                            _notes[item.id]!.text,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          )
                                        : null,
                                trailing: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    IconButton(
                                      icon:
                                          const Icon(Icons.edit_note_outlined),
                                      onPressed: () async {
                                        final ctrl = _notes[item.id]!;
                                        await showDialog(
                                          context: context,
                                          builder: (_) => AlertDialog(
                                            title: Text(item.name),
                                            content: TextField(
                                              controller: ctrl,
                                              maxLines: 3,
                                              decoration: const InputDecoration(
                                                hintText: 'Add note...',
                                                border: OutlineInputBorder(),
                                              ),
                                              onChanged: (_) => _sync(),
                                            ),
                                            actions: [
                                              TextButton(
                                                onPressed: () =>
                                                    Navigator.pop(context),
                                                child: const Text('Done'),
                                              )
                                            ],
                                          ),
                                        );
                                      },
                                    ),
                                    IconButton(
                                      icon: const Icon(Icons.delete_outline),
                                      onPressed: () {
                                        setState(() {
                                          _notes[item.id]?.dispose();
                                          _notes.remove(item.id);
                                          _selected.remove(item.id);
                                          _sync();
                                        });
                                      },
                                    ),
                                  ],
                                ),
                              ),
                            );
                          }).toList(),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 12),

          // ================== MEDICATIONS ==================
          SectionCard(
            title: 'Medications',
            icon: Icons.medication_outlined,
            children: [
              TextFormField(
                controller: widget.medicationsCtrl,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Medications',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class DiagnosisItem {
  final int id;
  final String name;

  DiagnosisItem({
    required this.id,
    required this.name,
  });
}
