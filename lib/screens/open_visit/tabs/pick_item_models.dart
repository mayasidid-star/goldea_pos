class PickItem {
  final int id;
  final String name;
  final String section;

  PickItem({
    required this.id,
    required this.name,
    required this.section,
  });

  String get key => '$section:$id';
}

class PickItemWithNotes {
  final int id;
  final String section;
  final String name;
  final String note;

  PickItemWithNotes({
    required this.id,
    required this.section,
    required this.name,
    required this.note,
  });
}
