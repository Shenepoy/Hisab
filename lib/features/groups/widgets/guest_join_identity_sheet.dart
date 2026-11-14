import 'package:easy_localization/easy_localization.dart';
import 'package:material_ui/material_ui.dart';
import 'package:hisab_backend/hisab_backend.dart';
import 'package:safaeh/safaeh.dart';

import '../../../core/layout/responsive_sheet.dart';
import '../../../core/widgets/participant_avatar.dart';

/// How a guest wants to appear when joining.
class GuestJoinIdentity {
  const GuestJoinIdentity._({this.name, this.participantId, this.displayName});

  factory GuestJoinIdentity.typedName(String name) =>
      GuestJoinIdentity._(name: name, displayName: name);

  factory GuestJoinIdentity.claim({
    required String participantId,
    required String displayName,
  }) => GuestJoinIdentity._(
    participantId: participantId,
    displayName: displayName,
  );

  final String? name;
  final String? participantId;
  final String? displayName;
}

Future<GuestJoinIdentity?> showGuestJoinIdentitySheet(
  BuildContext context, {
  String? token,
  List<Map<String, dynamic>>? people,
  String titleKey = 'invite_guest_who_are_you',
  String confirmKey = 'invite_join_without_account',
}) {
  return showResponsiveSheet<GuestJoinIdentity>(
    context: context,
    title: titleKey.tr(),
    isScrollControlled: true,
    child: _GuestJoinIdentityBody(
      token: token,
      people: people,
      confirmKey: confirmKey,
    ),
  );
}

class _GuestJoinIdentityBody extends StatefulWidget {
  const _GuestJoinIdentityBody({
    this.token,
    this.people,
    required this.confirmKey,
  });

  final String? token;
  final List<Map<String, dynamic>>? people;
  final String confirmKey;

  @override
  State<_GuestJoinIdentityBody> createState() => _GuestJoinIdentityBodyState();
}

class _GuestJoinIdentityBodyState extends State<_GuestJoinIdentityBody> {
  final _nameController = TextEditingController();
  List<Map<String, dynamic>> _people = const [];
  bool _loading = true;
  String? _selectedId;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final preset = widget.people;
    if (preset != null) {
      setState(() {
        _people = preset;
        _loading = false;
      });
      return;
    }
    try {
      final invites = cloudBackend?.invites;
      final token = widget.token;
      final rows = invites == null || token == null
          ? const <Map<String, dynamic>>[]
          : await invites.claimableParticipants(token);
      if (!mounted) return;
      setState(() {
        _people = rows;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = error.toString();
      });
    }
  }

  void _submit() {
    final selected = _selectedId;
    if (selected != null) {
      final row = _people.cast<Map<String, dynamic>?>().firstWhere(
        (person) => person?['id']?.toString() == selected,
        orElse: () => null,
      );
      final display = (row?['name'] as String?)?.trim() ?? '';
      Navigator.of(context).pop(
        GuestJoinIdentity.claim(participantId: selected, displayName: display),
      );
      return;
    }
    final typed = _nameController.text.trim();
    if (typed.isEmpty || typed.length > 100) return;
    Navigator.of(context).pop(GuestJoinIdentity.typedName(typed));
  }

  @override
  Widget build(BuildContext context) {
    final canSubmit =
        _selectedId != null ||
        (_nameController.text.trim().isNotEmpty &&
            _nameController.text.trim().length <= 100);
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _nameController,
            enabled: _selectedId == null,
            maxLength: 100,
            decoration: InputDecoration(
              labelText: 'invite_guest_type_name'.tr(),
            ),
            onChanged: (_) => setState(() {}),
          ),
          if (_loading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 16),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_error != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            )
          else if (_people.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              'invite_guest_choose_person'.tr(),
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: 8),
            for (final person in _people) _personTile(person),
          ],
          const SizedBox(height: 16),
          FilledButton(
            onPressed: canSubmit ? _submit : null,
            child: Text(widget.confirmKey.tr()),
          ),
        ],
      ),
    );
  }

  Widget _personTile(Map<String, dynamic> person) {
    final id = person['id']?.toString() ?? '';
    final name = (person['name'] as String?) ?? '';
    final avatarId = person['avatar_id'] as String?;
    final selected = _selectedId == id;
    return ListTile(
      leading: ParticipantAvatar(name: name, avatarId: avatarId),
      title: SafaehUserText(name, maxLines: 1, overflow: TextOverflow.ellipsis),
      selected: selected,
      onTap: () {
        setState(() {
          if (selected) {
            _selectedId = null;
          } else {
            _selectedId = id;
            _nameController.clear();
          }
        });
      },
    );
  }
}
