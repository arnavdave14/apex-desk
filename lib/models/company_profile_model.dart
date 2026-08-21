class CompanyProfileModel {
  final String id;
  final String? logoUrl;
  final String companyName;
  final String tagline;
  final String? website;
  final String email;
  final String phone;
  final String address;
  final String createdAt;
  final String updatedAt;
  final String status;

  const CompanyProfileModel({
    required this.id,
    this.logoUrl,
    required this.companyName,
    required this.tagline,
    this.website,
    required this.email,
    required this.phone,
    required this.address,
    required this.createdAt,
    required this.updatedAt,
    this.status = 'Active',
  });

  factory CompanyProfileModel.fromMap(Map<String, dynamic> map) {
    final now = DateTime.now().toIso8601String();
    return CompanyProfileModel(
      id: map['id'] ?? 'cp_default',
      logoUrl: map['logoUrl'],
      companyName: map['companyName'] ?? 'ApexDesk Technologies',
      tagline: map['tagline'] ?? 'Smart Enterprise Desktop Operations Suite',
      website: map['website'] ?? 'https://apexdesk.io',
      email: map['email'] ?? 'support@apexdesk.io',
      phone: map['phone'] ?? '+1 (800) 555-0199',
      address:
          map['address'] ??
          '100 Technology Plaza, Suite 400, San Francisco, CA',
      createdAt: map['createdAt'] ?? now,
      updatedAt: map['updatedAt'] ?? now,
      status: map['status'] ?? 'Active',
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'logoUrl': logoUrl,
      'companyName': companyName,
      'tagline': tagline,
      'website': website,
      'email': email,
      'phone': phone,
      'address': address,
      'createdAt': createdAt,
      'updatedAt': updatedAt,
      'status': status,
    };
  }

  CompanyProfileModel copyWith({
    String? id,
    String? logoUrl,
    String? companyName,
    String? tagline,
    String? website,
    String? email,
    String? phone,
    String? address,
    String? createdAt,
    String? updatedAt,
    String? status,
  }) {
    return CompanyProfileModel(
      id: id ?? this.id,
      logoUrl: logoUrl ?? this.logoUrl,
      companyName: companyName ?? this.companyName,
      tagline: tagline ?? this.tagline,
      website: website ?? this.website,
      email: email ?? this.email,
      phone: phone ?? this.phone,
      address: address ?? this.address,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? DateTime.now().toIso8601String(),
      status: status ?? this.status,
    );
  }
}
