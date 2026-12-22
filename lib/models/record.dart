typedef Record = Map<Object?, Object?>;

String field(Record row, String key, [String fallback = '']) =>
    row[key]?.toString() ?? fallback;

int? number(Record row, String key) => int.tryParse(field(row, key));

List<Record> records(Object? value) => (value as List<Object?>).cast<Record>();
