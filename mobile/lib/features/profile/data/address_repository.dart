import '../../../core/networking/api_client.dart';

class Address {
  const Address({
    required this.id,
    required this.label,
    required this.recipient,
    required this.phone,
    required this.addressLine,
    required this.city,
    required this.isDefault,
    this.instructions,
  });

  factory Address.fromJson(Json j) => Address(
    id: j['id'] as String,
    label: j['label'] as String,
    recipient: j['recipient'] as String,
    phone: j['phone'] as String,
    addressLine: j['addressLine'] as String,
    city: j['city'] as String,
    instructions: j['instructions'] as String?,
    isDefault: j['isDefault'] as bool,
  );

  final String id;
  final String label;
  final String recipient;
  final String phone;
  final String addressLine;
  final String city;
  final String? instructions;
  final bool isDefault;

  String get oneLine => '$addressLine, $city';
}

class AddressInput {
  const AddressInput({
    required this.label,
    required this.recipient,
    required this.phone,
    required this.addressLine,
    required this.city,
    this.instructions,
    this.isDefault = false,
  });

  final String label;
  final String recipient;
  final String phone;
  final String addressLine;
  final String city;
  final String? instructions;
  final bool isDefault;

  Json toJson() => {
    'label': label,
    'recipient': recipient,
    'phone': phone,
    'addressLine': addressLine,
    'city': city,
    'instructions': instructions ?? '',
    'isDefault': isDefault,
  };
}

class AddressRepository {
  const AddressRepository(this._api);

  final ApiClient _api;

  Future<List<Address>> list() async => (await _api.get('/addresses')).list.map(Address.fromJson).toList();

  Future<Address> create(AddressInput input) async => Address.fromJson(
    (await _api.post('/addresses', body: input.toJson())).json,
  );

  Future<Address> update(String id, AddressInput input) async => Address.fromJson(
    (await _api.patch('/addresses/$id', body: input.toJson())).json,
  );

  Future<Address> makeDefault(String id) async => Address.fromJson(
    (await _api.patch('/addresses/$id', body: {'isDefault': true})).json,
  );

  Future<void> delete(String id) => _api.delete('/addresses/$id');
}
