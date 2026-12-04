import 'package:material_ui/material_ui.dart';

import 'app_ui.dart';
import 'data/school_post_categories.dart';
import 'data/school_registry.dart';
import 'data/support_requests.dart';
import 'school_applications_page.dart';
import 'school_sign_in_settings.dart';
import 'school_post_category_page.dart';
import 'school_post_review_page.dart';
import 'data/school_post_review.dart';
import 'support_inbox_page.dart';
import 'data/school_chat_groups.dart';
import 'school_group_ui.dart';

class CompassAdminPage extends StatelessWidget {
  const CompassAdminPage({
    super.key,
    required this.repository,
    required this.canReviewApplications,
    required this.schools,
    this.watchSupportMessages,
    this.postCategoriesForSchool,
    this.postReviewForSchool,
    this.groupsForSchool,
  });

  final SchoolRegistrationRepository repository;
  final bool canReviewApplications;
  final List<RegisteredSchool> schools;
  final SchoolPostCategories Function(String schoolId)? postCategoriesForSchool;
  final SchoolPostReview Function(String schoolId)? postReviewForSchool;
  final SchoolChatGroups Function(String schoolId)? groupsForSchool;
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
                          if (groupsForSchool case final groups?)
                            ListTile(
                              contentPadding: EdgeInsets.zero,
                              title: const Text('School groups'),
                              leading: const Icon(Icons.group_outlined),
                              trailing: const Icon(Icons.chevron_right),
                              onTap: () => Navigator.of(context).push<void>(
                                MaterialPageRoute(
                                  builder: (_) => SchoolGroupNamesPage(
                                    schoolName: school.name,
                                    groups: groups(school.id),
                                  ),
                                ),
                              ),
                            ),
                          if (postReviewForSchool case final review?)
                            ListTile(
                              contentPadding: EdgeInsets.zero,
                              title: const Text('Post review'),
                              leading: const Icon(Icons.fact_check_outlined),
                              trailing: const Icon(Icons.chevron_right),
                              onTap: () => Navigator.of(context).push<void>(
                                MaterialPageRoute(
                                  builder: (_) => SchoolPostReviewPage(
                                    repository: review(school.id),
                                  ),
                                ),
                              ),
                            ),
                          if (postCategoriesForSchool case final categories?)
                            ListTile(
                              contentPadding: EdgeInsets.zero,
                              title: const Text('Post categories'),
                              leading: const Icon(Icons.label_outline),
                              trailing: const Icon(Icons.chevron_right),
                              onTap: () => Navigator.of(context).push<void>(
                                MaterialPageRoute(
                                  builder: (_) => SchoolPostCategoryPage(
                                    schoolName: school.name,
                                    repository: categories(school.id),
                                  ),
                                ),
                              ),
                            ),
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
