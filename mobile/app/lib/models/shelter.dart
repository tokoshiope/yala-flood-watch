import 'package:yala_flood_app/config/app_config.dart';

/// ศูนย์พักพิงชั่วคราว จ.ยะลา (ตรงกับ backend/registry/shelters.yaml v3)
class Shelter {
  const Shelter({
    required this.nameTh,
    required this.amphoeTh,
    required this.addressTh,
    required this.lat,
    required this.lng,
    this.id = '',
    this.capacity,
    this.phone,
    this.notesTh = '',
    this.isHistoricalUnconfirmed = false,
    this.status = 'standby',
    this.source = '',
  });

  final String id;
  final String nameTh;
  final String amphoeTh;
  final String addressTh;
  final double lat;
  final double lng;
  final int? capacity;
  final String? phone;
  final String notesTh;
  final bool isHistoricalUnconfirmed;
  final String status;
  final String source;

  String get capacityLabel => capacity == null ? 'ไม่ระบุ' : 'รองรับ ~$capacity คน';

  /// แปลงศูนย์พักพิงจาก CDN Snapshot (`latest.json` → `shelters[]`) สำหรับอัปเดต OTA ทันทีโดยไม่ต้องออกบิลด์ใหม่
  static Shelter? fromJson(Map<String, dynamic> json) {
    final name = (json['name'] ?? json['nameTh'])?.toString().trim() ?? '';
    final amphoe = (json['amphoe'] ?? json['amphoeTh'])?.toString().trim() ?? '';
    final lat = (json['lat'] as num?)?.toDouble();
    final lng = ((json['lon'] ?? json['lng']) as num?)?.toDouble();
    if (name.isEmpty ||
        amphoe.isEmpty ||
        lat == null ||
        lng == null ||
        !lat.isFinite ||
        !lng.isFinite ||
        lat < 5.5 ||
        lat > 7.2 ||
        lng < 100.5 ||
        lng > 101.9) {
      return null;
    }
    return Shelter(
      id: json['id']?.toString().trim() ?? '',
      nameTh: name,
      amphoeTh: amphoe,
      addressTh: (json['address'] ?? json['addressTh'])?.toString().trim() ?? '',
      lat: lat,
      lng: lng,
      capacity: (json['capacity'] as num?)?.toInt(),
      phone: json['phone']?.toString().trim(),
      notesTh: (json['notes'] ?? json['notesTh'])?.toString().trim() ?? '',
      isHistoricalUnconfirmed: json['is_historical_unconfirmed'] == true ||
          json['isHistoricalUnconfirmed'] == true,
      status: json['status']?.toString().trim() ?? 'standby',
      source: json['source']?.toString().trim() ?? '',
    );
  }
}

/// ศูนย์พักพิงชั่วคราว จ.ยะลา ตรงกับ backend/registry/shelters.yaml (v3)
const List<Shelter> kYalaShelters = [
  Shelter(
    nameTh: 'อาคารเรียนรู้ TK Park ยะลา (หลังเก่า)',
    amphoeTh: 'เมืองยะลา',
    addressTh: 'เขตเทศบาลนครยะลา อ.เมืองยะลา',
    lat: 6.5415,
    lng: 101.2812,
    phone: AppConfig.emergencyYalaMunicipality,
    notesTh: 'ศูนย์พักพิงชั่วคราวหลักเขตเทศบาลนครยะลา',
  ),
  Shelter(
    nameTh: 'โรงเรียนเทศบาล 2 (มลายูบางกอก)',
    amphoeTh: 'เมืองยะลา',
    addressTh: 'เขตเทศบาลนครยะลา อ.เมืองยะลา',
    lat: 6.5468,
    lng: 101.2896,
    phone: AppConfig.emergencyYalaMunicipality,
    notesTh: 'ศูนย์พักพิงชั่วคราวเขตเทศบาลนครยะลา',
  ),
  Shelter(
    nameTh: 'โรงเรียนเทศบาล 3 (วัดพุทธภูมิ)',
    amphoeTh: 'เมืองยะลา',
    addressTh: 'เขตเทศบาลนครยะลา อ.เมืองยะลา',
    lat: 6.5398,
    lng: 101.2775,
    phone: AppConfig.emergencyYalaMunicipality,
    notesTh: 'ศูนย์พักพิงชั่วคราวเขตเทศบาลนครยะลา',
  ),
  Shelter(
    nameTh: 'มัสยิดกลางประจำจังหวัดยะลา',
    amphoeTh: 'เมืองยะลา',
    addressTh: 'ถนนสิโรรส ต.สะเตง อ.เมืองยะลา',
    lat: 6.5482,
    lng: 101.2837,
    phone: AppConfig.emergencyYalaMunicipality,
    notesTh: 'ศูนย์พักพิงชั่วคราวเขตเทศบาลนครยะลา',
  ),
  Shelter(
    nameTh: 'วัดนิโรธสังฆาราม (ต.สะเตง)',
    amphoeTh: 'เมืองยะลา',
    addressTh: 'ต.สะเตง อ.เมืองยะลา',
    lat: 6.5378,
    lng: 101.2874,
    phone: AppConfig.emergencyYalaMunicipality,
    notesTh: 'เคยเปิดเป็นศูนย์พักพิงและโรงทานช่วยเหลือผู้ประสบภัยน้ำท่วมยะลา พ.ศ. 2567',
  ),
  Shelter(
    nameTh: 'วัดรังสิตาวาส (ต.กายูบอเกาะ)',
    amphoeTh: 'รามัน',
    addressTh: 'ต.กายูบอเกาะ อ.รามัน จ.ยะลา',
    lat: 6.4792,
    lng: 101.4254,
    phone: AppConfig.emergencyYalaCenter,
    notesTh: 'เคยเปิดเป็นศูนย์พักพิงและโรงทานรับผู้ประสบภัยน้ำท่วมใหญ่ อ.รามัน พ.ศ. 2567',
    isHistoricalUnconfirmed: true,
  ),
  Shelter(
    nameTh: 'อาคารอเนกประสงค์ เทศบาลตำบลยะหา / หอประชุมที่ว่าการอำเภอยะหา',
    amphoeTh: 'ยะหา',
    addressTh: 'ต.ยะหา อ.ยะหา จ.ยะลา',
    lat: 6.4767,
    lng: 101.1398,
    phone: AppConfig.emergencyYalaCenter,
    notesTh: 'เคยใช้เป็นศูนย์บัญชาการและจุดพักพิงชั่วคราวตามแผนเผชิญเหตุ อ.ยะหา',
    isHistoricalUnconfirmed: true,
  ),
  Shelter(
    nameTh: 'อาคารอเนกประสงค์ อบต.กรงปินัง / ที่ว่าการอำเภอกรงปินัง',
    amphoeTh: 'กรงปินัง',
    addressTh: 'ต.กรงปินัง อ.กรงปินัง จ.ยะลา',
    lat: 6.4167,
    lng: 101.2833,
    phone: AppConfig.emergencyYalaCenter,
    notesTh: 'จุดรองรับผู้ประสบภัยน้ำป่าไหลหลากตามแผนเผชิญเหตุ อ.กรงปินัง',
    isHistoricalUnconfirmed: true,
  ),
  Shelter(
    nameTh: 'หอประชุมที่ว่าการอำเภอบันนังสตา / เทศบาลตำบลบันนังสตา',
    amphoeTh: 'บันนังสตา',
    addressTh: 'ต.บันนังสตา อ.บันนังสตา จ.ยะลา',
    lat: 6.2620,
    lng: 101.2680,
    phone: AppConfig.emergencyYalaCenter,
    notesTh: 'จุดรองรับผู้ประสบภัยท้ายเขื่อนบางลางตามแผนเผชิญเหตุ อ.บันนังสตา',
    isHistoricalUnconfirmed: true,
  ),
  Shelter(
    nameTh: 'อาคารอเนกประสงค์ เทศบาลเมืองเบตง / ศูนย์เยาวชนเทศบาลเมืองเบตง',
    amphoeTh: 'เบตง',
    addressTh: 'ต.เบตง อ.เบตง จ.ยะลา',
    lat: 5.7743,
    lng: 101.0723,
    phone: AppConfig.emergencyYalaCenter,
    notesTh: 'จุดพักพิงชั่วคราวกรณีน้ำป่าและดินสไลด์ อ.เบตง (พ.ศ. 2567)',
    isHistoricalUnconfirmed: true,
  ),
  Shelter(
    nameTh: 'หอประชุมที่ว่าการอำเภอธารโต / อาคารอเนกประสงค์ อบต.ธารโต',
    amphoeTh: 'ธารโต',
    addressTh: 'ต.ธารโต อ.ธารโต จ.ยะลา',
    lat: 6.1525,
    lng: 101.0809,
    phone: AppConfig.emergencyYalaCenter,
    notesTh: 'จุดปลอดภัยสำหรับพื้นที่เสี่ยงน้ำป่าไหลหลาก อ.ธารโต',
    isHistoricalUnconfirmed: true,
  ),
  Shelter(
    nameTh: 'หอประชุมที่ว่าการอำเภอกาบัง / อาคารอเนกประสงค์ อบต.กาบัง',
    amphoeTh: 'กาบัง',
    addressTh: 'ต.กาบัง อ.กาบัง จ.ยะลา',
    lat: 6.4590,
    lng: 101.0230,
    phone: AppConfig.emergencyYalaCenter,
    notesTh: 'จุดปลอดภัยสำหรับพื้นที่เสี่ยงน้ำป่าไหลหลาก อ.กาบัง',
    isHistoricalUnconfirmed: true,
  ),
];

const List<Shelter> kSampleShelters = kYalaShelters;
