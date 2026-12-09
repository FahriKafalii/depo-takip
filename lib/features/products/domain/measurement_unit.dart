enum MeasurementUnit {
  litre('litre', 'Litre', 'L'),
  kilogram('kilogram', 'Kilogram', 'kg'),
  piece('piece', 'Adet', 'adet');

  const MeasurementUnit(this.storageValue, this.label, this.symbol);

  final String storageValue;
  final String label;
  final String symbol;

  bool allowsScale(int scale) {
    if (this == MeasurementUnit.piece) return scale == 1;
    return scale == 1 || scale == 10 || scale == 100 || scale == 1000;
  }
}
