class UserModel {
  final int id;
  final String name;
  final String email;
  final String? phone;
  final String? gender;        // 'male' | 'female' | 'other'
  final DateTime? dob;         // date of birth
  final String? birthLocation; // birth place for kundali

  const UserModel({
    required this.id,
    required this.name,
    required this.email,
    this.phone,
    this.gender,
    this.dob,
    this.birthLocation,
  });

  factory UserModel.fromJson(Map<String, dynamic> json) => UserModel(
        id: json['id'] as int,
        name: json['name'] as String,
        email: json['email'] as String,
        phone: json['phone'] as String?,
        gender: json['gender'] as String?,
        dob: json['dob'] != null
            ? DateTime.tryParse(json['dob'] as String)
            : null,
        birthLocation: json['birth_location'] as String?,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'email': email,
        if (phone != null) 'phone': phone,
        if (gender != null) 'gender': gender,
        if (dob != null)
          'dob':
              '${dob!.year}-${dob!.month.toString().padLeft(2, '0')}-${dob!.day.toString().padLeft(2, '0')}',
        if (birthLocation != null) 'birth_location': birthLocation,
      };

  String get genderLabel {
    switch (gender) {
      case 'male':
        return 'Male';
      case 'female':
        return 'Female';
      case 'other':
        return 'Other';
      default:
        return '';
    }
  }
}
