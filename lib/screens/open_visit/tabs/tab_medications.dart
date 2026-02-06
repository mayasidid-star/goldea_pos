import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';

import '../../../core/api/api_service.dart';
import '../widgets/section_card.dart';
import 'pick_item_models.dart';

class TabMedications extends StatefulWidget {
  final int visitId;
  final void Function(List<PickItemWithNotes>) onMedicationsChanged;

  const TabMedications({
    super.key,
    required this.visitId,
    required this.onMedicationsChanged,
  });

  @override
  State<TabMedications> createState() => _TabMedicationsState();
}

class _TabMedicationsState extends State<TabMedications>
    with AutomaticKeepAliveClientMixin {
  final TextEditingController _q = TextEditingController();

  final List<_MedicationItem> _results = [];
  final Map<int, _MedicationItem> _selected = {};

  final Map<int, TextEditingController> _dose = {};
  final Map<int, TextEditingController> _freq = {};
  final Map<int, TextEditingController> _duration = {};
  final Map<int, TextEditingController> _notes = {};

  bool _loading = false;
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    _loadSaved();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _q.dispose();
    for (final c in [
      ..._dose.values,
      ..._freq.values,
      ..._duration.values,
      ..._notes.values,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  // ================= LOAD SAVED =================
  Future<void> _loadSaved() async {
    final res = await ApiService.get('/visit-medical-items/${widget.visitId}');
    if (res.statusCode != 200) return;

    final data = jsonDecode(res.body);
    if (data is! List) return;

    _selected.clear();

    for (final row in data) {
      final section = (row['section'] ?? '').toString().toLowerCase();
      if (section != 'medications' && section != 'medication') continue;

      final id = (row['itemId'] as num).toInt();

      String name =
          (row['itemName'] ??
                  row['item_name'] ??
                  row['name'] ??
                  row['medicationName'] ??
                  '')
              .toString();

      if (name.isEmpty) name = 'Medication #$id';

      final rawNotes = (row['notes'] ?? '').toString();

      String extract(String key) {
        final m =
            RegExp('$key=([^|]*)', caseSensitive: false).firstMatch(rawNotes);
        return m == null ? '' : (m.group(1) ?? '');
      }

      final item = _MedicationItem(id: id, name: name);
      _selected[id] = item;

      _dose[id] = TextEditingController(text: extract('dose'));
      _freq[id] = TextEditingController(text: extract('freq'));
      _duration[id] = TextEditingController(text: extract('duration'));
      _notes[id] = TextEditingController(text: extract('notes'));
    }

    _sync();
    if (mounted) setState(() {});
  }

  // ================= SEARCH =================
  void _onSearchChanged(String q) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), () {
      _search(q);
    });
  }

  Future<void> _search(String q) async {
    final query = q.trim();
    if (query.isEmpty) {
      if (mounted) setState(() => _results.clear());
      return;
    }

    if (mounted) setState(() => _loading = true);

    try {
      final res = await ApiService.get(
        '/medical-settings/medication/search?q=$query&limit=50',
      );

      if (res.statusCode != 200) return;

      final body = jsonDecode(res.body);
      if (body is! List) return;

      _results
        ..clear()
        ..addAll(body.map<_MedicationItem>((e) {
          return _MedicationItem(
            id: (e['id'] as num).toInt(),
            name: (e['name'] ?? '').toString(),
          );
        }));

      if (mounted) setState(() {});
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  // ================= SYNC =================
  void _sync() {
    final list = _selected.values.map((e) {
      return PickItemWithNotes(
        id: e.id,
        name: e.name,
        section: 'medications',
        note:
            'dose=${_dose[e.id]?.text}|freq=${_freq[e.id]?.text}|duration=${_duration[e.id]?.text}|notes=${_notes[e.id]?.text}',
      );
    }).toList();

    widget.onMedicationsChanged(list);
  }

  @override
  bool get wantKeepAlive => true;

  // ================= UI =================
  @override
  Widget build(BuildContext context) {
    super.build(context);

    return Padding(
      padding: const EdgeInsets.all(12),
      child: Row(
        children: [
          // ================= LEFT =================
          Expanded(
            flex: 2,
            child: SectionCard(
              title: 'Search Medications',
              icon: Icons.search,
              children: [
                TextField(
                  controller: _q,
                  onChanged: _onSearchChanged,
                  decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.search),
                    hintText: 'Search medication...',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 8),
                if (_loading) const LinearProgressIndicator(minHeight: 2),
                const SizedBox(height: 8),
                Expanded(
                  child: _results.isEmpty
                      ? const Center(child: Text('Type to search medications'))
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
                                          _dose[it.id] = TextEditingController();
                                          _freq[it.id] = TextEditingController();
                                          _duration[it.id] =
                                              TextEditingController();
                                          _notes[it.id] = TextEditingController();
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

          // ================= RIGHT =================
          Expanded(
            flex: 3,
            child: SectionCard(
              title: 'Prescription',
              icon: Icons.medication_outlined,
              children: [
                if (_selected.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(24),
                    child: Center(child: Text('No medications selected')),
                  )
                else
                  Expanded(
                    child: ListView.builder(
                      itemCount: _selected.length,
                      itemBuilder: (_, index) {
                        final item = _selected.values.elementAt(index);

                        return Card(
                          margin: const EdgeInsets.symmetric(vertical: 6),
                          child: Padding(
                            padding: const EdgeInsets.all(10),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(item.name,
                                    style: const TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.bold)),
                                const SizedBox(height: 6),
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    _chipField(_dose[item.id]!, 'Dose'),
                                    const SizedBox(height: 8),
                                    const Text('Frequency'),
                                    _freqButtons(item.id),
                                    const SizedBox(height: 8),
                                    _chipField(_duration[item.id]!, 'Duration'),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                Row(
                                  children: [
                                    _quickDose(item.id, '1x1'),
                                    _quickDose(item.id, '2x1'),
                                    _quickDose(item.id, '3x1'),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                TextField(
                                  controller: _notes[item.id],
                                  maxLines: 2,
                                  decoration: const InputDecoration(
                                    hintText: 'Notes...',
                                    border: OutlineInputBorder(),
                                    isDense: true,
                                  ),
                                  onChanged: (_) => _sync(),
                                ),
                                Align(
                                  alignment: Alignment.centerRight,
                                  child: TextButton.icon(
                                    onPressed: () {
                                      setState(() {
                                        _selected.remove(item.id);
                                        _dose.remove(item.id)?.dispose();
                                        _freq.remove(item.id)?.dispose();
                                        _duration.remove(item.id)?.dispose();
                                        _notes.remove(item.id)?.dispose();
                                        _sync();
                                      });
                                    },
                                    icon: const Icon(Icons.delete_outline,
                                        color: Colors.red),
                                    label: const Text('Remove',
                                        style: TextStyle(color: Colors.red)),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _chipField(TextEditingController c, String hint) {
    return SizedBox(
      width: 140,
      child: TextField(
        controller: c,
        decoration: InputDecoration(
          labelText: hint,
          isDense: true,
          border: const OutlineInputBorder(),
        ),
        onChanged: (_) => _sync(),
      ),
    );
  }

  Widget _quickDose(int id, String text) {
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: OutlinedButton(
        onPressed: () {
          _dose[id]?.text = text;
          _sync();
        },
        child: Text(text),
      ),
    );
  }

  Widget _freqButtons(int id) {
    final options = ['1x1', '2x1', '3x1', '4x1'];

    return Wrap(
      spacing: 6,
      children: options.map((opt) {
        final selected = _freq[id]?.text == opt;

        return ChoiceChip(
          label: Text(opt),
          selected: selected,
          onSelected: (_) {
            setState(() {
              _freq[id]?.text = opt;
              _sync();
            });
          },
        );
      }).toList(),
    );
  }
}

class _MedicationItem {
  final int id;
  final String name;

  _MedicationItem({required this.id, required this.name});
}
