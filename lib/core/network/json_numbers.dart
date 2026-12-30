int? parseJsonInt(Object? value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  return int.tryParse(value?.toString() ?? '');
}

num? parseJsonNum(Object? value) {
  if (value is num) return value;
  return num.tryParse(value?.toString() ?? '');
}
