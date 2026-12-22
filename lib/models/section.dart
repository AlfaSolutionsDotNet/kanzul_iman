import 'record.dart';

class Section {
  const Section(this.row, {this.isPara = false});

  final Record row;
  final bool isPara;

  int get id => number(row, 'id')!;
  int get verses => number(row, 'verses') ?? 0;
  String get title => field(row, 'title');
  String get arabic => field(row, 'arabic');
  String get type => field(row, 'type');
  String get savedName => isPara ? 'Para $id - $title' : title;
}
