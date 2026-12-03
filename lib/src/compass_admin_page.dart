import 'package:material_ui/material_ui.dart';

import 'app_ui.dart';
import 'data/school_registry.dart';
import 'data/support_requests.dart';
import 'school_applications_page.dart';
import 'school_sign_in_settings.dart';
import 'support_inbox_page.dart';

class CompassAdminPage extends StatelessWidget {
  const CompassAdminPage({
    super.key,
    required this.repository,
    required this.canReviewApplications,
    required this.schools,
    this.watchSupportMessages,
  });

  final SchoolRegistrationRepository repository;
  final bool canReviewApplications;
  final List<RegisteredSchool> schools;
  final Stream<List<SupportMessage>> Function()? watchSupportMessages;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Administration')),
    body: SafeArea(
      top: false,
      child: ContentColumn(
        maxWidth: 560,
        children: [
          if (watchSupportMessages case final watchMessages?)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.mail_outline),
              title: const Text('Support inbox'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.of(context).push<void>(
                MaterialPageRoute(
                  builder: (_) =>
                      SupportInboxPage(watchMessages: watchMessages),
                ),
              ),
            ),
          if (canReviewApplications)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.assignment_outlined),
              title: const Text('School applications'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.of(context).push<void>(
                MaterialPageRoute(
                  builder: (_) =>
                      SchoolApplicationsPage(repository: repository),
                ),
              ),
            ),
          for (final school in schools)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.school_outlined),
              title: Text(school.name),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.of(context).push<void>(
                MaterialPageRoute(
                  builder: (_) => Scaffold(
                    appBar: AppBar(title: Text(school.name)),
                    body: SafeArea(
                      top: false,
                      child: ContentColumn(
                        maxWidth: 560,
                        children: [
                          SchoolSignInSettings(
                            repository: repository,
                            schoolId: school.id,
                            showLoadStatus: true,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    ),
  );
}
