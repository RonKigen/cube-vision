// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'cached_face_data.dart';

// **************************************************************************
// TypeAdapterGenerator
// **************************************************************************

class CachedStickerDataAdapter extends TypeAdapter<CachedStickerData> {
  @override
  final int typeId = 0;

  @override
  CachedStickerData read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    final fields = <int, dynamic>{
      for (int i = 0; i < numOfFields; i++) reader.readByte(): reader.read(),
    };
    return CachedStickerData(
      row: fields[0] as int,
      col: fields[1] as int,
      hue: fields[2] as double,
      saturation: fields[3] as double,
      value: fields[4] as double,
      colorIndex: fields[5] as int?,
    );
  }

  @override
  void write(BinaryWriter writer, CachedStickerData obj) {
    writer
      ..writeByte(6)
      ..writeByte(0)
      ..write(obj.row)
      ..writeByte(1)
      ..write(obj.col)
      ..writeByte(2)
      ..write(obj.hue)
      ..writeByte(3)
      ..write(obj.saturation)
      ..writeByte(4)
      ..write(obj.value)
      ..writeByte(5)
      ..write(obj.colorIndex);
  }

  @override
  int get hashCode => typeId.hashCode;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CachedStickerDataAdapter &&
          runtimeType == other.runtimeType &&
          typeId == other.typeId;
}

class CachedFaceDataAdapter extends TypeAdapter<CachedFaceData> {
  @override
  final int typeId = 1;

  @override
  CachedFaceData read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    final fields = <int, dynamic>{
      for (int i = 0; i < numOfFields; i++) reader.readByte(): reader.read(),
    };
    return CachedFaceData(
      faceIndex: fields[0] as int,
      imagePath: fields[1] as String,
      stickers: (fields[2] as List).cast<CachedStickerData>(),
      timestamp: fields[3] as DateTime,
    );
  }

  @override
  void write(BinaryWriter writer, CachedFaceData obj) {
    writer
      ..writeByte(4)
      ..writeByte(0)
      ..write(obj.faceIndex)
      ..writeByte(1)
      ..write(obj.imagePath)
      ..writeByte(2)
      ..write(obj.stickers)
      ..writeByte(3)
      ..write(obj.timestamp);
  }

  @override
  int get hashCode => typeId.hashCode;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CachedFaceDataAdapter &&
          runtimeType == other.runtimeType &&
          typeId == other.typeId;
}
