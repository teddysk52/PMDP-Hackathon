class PassengerAnnouncement {
  final String id;
  final String templateId;
  final String content;
  final DateTime createdAt;

  const PassengerAnnouncement({
    required this.id,
    required this.templateId,
    required this.content,
    required this.createdAt,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'templateId': templateId,
        'content': content,
        'createdAt': createdAt.toIso8601String(),
      };

  factory PassengerAnnouncement.fromJson(Map<String, dynamic> json) {
    return PassengerAnnouncement(
      id: json['id'] as String,
      templateId: json['templateId'] as String,
      content: json['content'] as String,
      createdAt: DateTime.parse(json['createdAt'] as String),
    );
  }
}

class AnnouncementTemplate {
  final String id;
  final String label;
  final String template;
  final List<String> variables; // e.g., ['stop', 'line', 'minutes']
  final String icon;

  const AnnouncementTemplate({
    required this.id,
    required this.label,
    required this.template,
    this.variables = const [],
    this.icon = '📢',
  });
}

// Predefined templates – Czech
const kAnnouncementTemplates = [
  AnnouncementTemplate(
    id: 'disruption',
    label: 'Porucha provozu',
    template: 'Narušení provozu. Řiďte se pokyny řidiče.',
    icon: '⚠️',
  ),
  AnnouncementTemplate(
    id: 'transfer',
    label: 'Přestupní info',
    template: 'Přestup na zastávce {stop}. Navazující linka {line} za ~{minutes} minut.',
    variables: ['stop', 'line', 'minutes'],
    icon: '🔄',
  ),
  AnnouncementTemplate(
    id: 'detour',
    label: 'Objížďka',
    template: 'Odklon trasy. Náhradní spoj z {stop}.',
    variables: ['stop'],
    icon: '↪️',
  ),
  AnnouncementTemplate(
    id: 'delay',
    label: 'Zpoždění',
    template: 'Zpoždění kvůli výpadku (~{minutes} min). Děkujeme za trpělivost.',
    variables: ['minutes'],
    icon: '⏱️',
  ),
  AnnouncementTemplate(
    id: 'evacuation',
    label: 'Opuštění vozu',
    template: 'Prosím opusťte vozidlo na zastávce {stop}. Řiďte se pokyny personálu.',
    variables: ['stop'],
    icon: '🚨',
  ),
  AnnouncementTemplate(
    id: 'custom',
    label: 'Vlastní zpráva',
    template: '{message}',
    variables: ['message'],
    icon: '✏️',
  ),
];
