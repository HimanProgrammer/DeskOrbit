/// DeskOrbit settings.
class Config {
  // Signaling: Supabase Realtime broadcast on the Creative Mind project.
  // Only the public (publishable) key is here; it can't read any data.
  static const supabaseUrl = 'https://obmnplusxczaqgxpgswh.supabase.co';
  static const supabaseKey = 'sb_publishable_6PcfsXOVH1G1fyNb82Y8SA_l-WU8XQb';

  /// STUN finds a direct path; TURN relays when two networks block each
  /// other (common on mobile data). The free Open Relay TURN is used to
  /// start; swap in a paid one (Cloudflare / Metered) for reliability.
  static const iceServers = <Map<String, dynamic>>[
    {'urls': 'stun:stun.l.google.com:19302'},
    {'urls': 'stun:stun1.l.google.com:19302'},
    {
      'urls': [
        'turn:openrelay.metered.ca:80',
        'turn:openrelay.metered.ca:443',
        'turn:openrelay.metered.ca:443?transport=tcp',
      ],
      'username': 'openrelayproject',
      'credential': 'openrelayproject',
    },
  ];
}
