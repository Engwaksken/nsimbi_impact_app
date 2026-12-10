import '../api/api_client.dart';

/// Which app experience an account gets. The server decides (login and
/// whoami return `audience`); the role mapping below is only a fallback for
/// servers that do not send it yet and must match outreach_api.php.
enum Audience { staff, client, startup, eso, backOffice, unknown }

Audience audienceFrom(String? audience, int role) {
  switch (audience) {
    case 'staff':
      return Audience.staff;
    case 'client':
      return Audience.client;
    case 'startup':
      return Audience.startup;
    case 'eso':
      return Audience.eso;
    case 'back_office':
      return Audience.backOffice;
  }
  switch (role) {
    case 2:
      return Audience.staff;
    case 3:
    case 4:
      return Audience.client;
    case 5:
      return Audience.startup;
    case 7:
      return Audience.eso;
    case 1:
    case 6:
      return Audience.backOffice;
  }
  return Audience.unknown;
}

class AppUser {
  const AppUser({
    required this.id,
    required this.role,
    required this.audience,
    this.username = '',
    this.email = '',
    this.fname = '',
    this.lname = '',
  });

  final int id;
  final int role;
  final Audience audience;
  final String username;
  final String email;
  final String fname;
  final String lname;

  String get displayName {
    final full = '$fname $lname'.trim();
    return full.isNotEmpty ? full : (username.isNotEmpty ? username : email);
  }

  factory AppUser.fromJson(Map<String, dynamic> j) {
    final role = asInt(j['role']);
    return AppUser(
      id: asInt(j['id']),
      role: role,
      audience: audienceFrom(j['audience']?.toString(), role),
      username: asString(j['username']),
      email: asString(j['email']),
      fname: asString(j['fname']),
      lname: asString(j['lname']),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'role': role,
        'audience': switch (audience) {
          Audience.staff => 'staff',
          Audience.client => 'client',
          Audience.startup => 'startup',
          Audience.eso => 'eso',
          Audience.backOffice => 'back_office',
          Audience.unknown => '',
        },
        'username': username,
        'email': email,
        'fname': fname,
        'lname': lname,
      };
}
