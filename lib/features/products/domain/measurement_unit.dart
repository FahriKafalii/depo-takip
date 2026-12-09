enum MeasurementUnit {
  litre('litre'),
  kilogram('kilogram'),
  piece('piece');

  const MeasurementUnit(this.storageValue);

  final String storageValue;

  bool allowsScale(int scale) {
    if (this == MeasurementUnit.piece) return scale == 1;
    return scale == 1 || scale == 10 || scale == 100 || scale == 1000;
  }
}
