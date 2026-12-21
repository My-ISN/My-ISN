import 'package:flutter/material.dart';
import 'package:myisn/rent_plan/staff/rent_plan_page.dart' as staff_rp;
import 'package:myisn/rent_plan/client/rent_plan_page.dart' as client_rp;
import 'package:myisn/todo_list/todo_list_page.dart';
import 'package:myisn/employees/employees_page.dart';
import 'package:myisn/work_log/work_log_page.dart';
import 'package:myisn/finance/finance_page.dart';
import 'package:myisn/personal_finance/personal_finance_page.dart';
import 'package:myisn/helpdesk/helpdesk_list_page.dart';
import 'package:myisn/ai_bot/ai_bot_page.dart';
import 'package:myisn/ai_bot/ai_chat_isn_page.dart';
import 'package:myisn/creative_idea/creative_idea_page.dart';
import 'package:myisn/intercom/intercom_page.dart';
import 'package:myisn/intercom/intercom_suara_page.dart';
import 'package:myisn/intercom/speaker_pc_page.dart';
import 'package:myisn/profile/profile_page.dart';
import 'package:myisn/dashboard/dashboard_page.dart';
import 'package:myisn/quicksend/quick_send_page.dart';
import 'package:myisn/job_desk/job_desk_page.dart';
import 'package:myisn/reports/reports_page.dart';
import 'package:myisn/projects/project_list_page.dart';
import 'package:myisn/tasks/task_list_page.dart';
import 'package:myisn/passwords/password_list_page.dart';
import 'package:myisn/rent_plan/staff/serah_terima_laptop_page.dart';
import 'package:myisn/rent_plan/staff/laptop_units_page.dart';
import 'package:myisn/rent_plan/staff/scan_laptop_detail_page.dart';
import 'package:myisn/crm/crm_page.dart';
import 'package:myisn/reminder/reminder_page.dart';
import 'package:myisn/notes/notes_page.dart';
import 'package:myisn/approval/approval_hub_page.dart';
import 'package:myisn/niken_phone/niken_phone_page.dart';
import 'package:myisn/reports/kurir_report_page.dart';

class AppModule {
  final String titleKey;
  final IconData icon;
  final Color color;
  final String? permission;
  final String categoryKey;
  final Widget Function(BuildContext, Map<String, dynamic>) pageBuilder;
  final String? tabTag;

  AppModule({
    required this.titleKey,
    required this.icon,
    required this.color,
    this.permission,
    required this.categoryKey,
    required this.pageBuilder,
    this.tabTag,
  });
}

class MenuRegistry {
  static List<AppModule> getModules(Map<String, dynamic> userData) {
    final bool isCustomer = userData['user_type'] == 'customer' ||
        userData['user_role_id'] == 21 ||
        userData['user_role_id'] == '21';

    // ── Deteksi Super Admin / Owner ──
    final String userType =
        (userData['user_type'] ?? '').toString().toLowerCase();
    final String roleName =
        (userData['role_name'] ?? '').toString().toLowerCase();
    final dynamic roleId = userData['user_role_id'] ?? userData['role_id'];
    final String userId =
        (userData['user_id'] ?? userData['id'] ?? '').toString();
    final String username =
        (userData['username'] ?? userData['user_name'] ?? '')
            .toString()
            .toLowerCase();
    final String email = (userData['email'] ?? '').toString().toLowerCase();

    // Pak Ridwan (Owner) TIDAK tercatat sebagai super_user di DB: dia
    // user_id 152, user_type 'staff', role_name 'STRATEGIC', role_id 42.
    final bool isOwnerRidwan = userId == '152' ||
        username == 'ridwan' ||
        (email.isNotEmpty && email.contains('ridwan')) ||
        roleName.contains('strategic') ||
        roleId == 42 ||
        roleId == '42';

    final bool isSuperAdmin = isOwnerRidwan ||
        userType == 'super_user' ||
        userType == 'company' ||
        userType == 'superadmin' ||
        userType == 'super_admin' ||
        roleName.contains('super admin') ||
        roleId == 1 ||
        roleId == '1';

    final bool isKurirOrAdmin = isSuperAdmin ||
        userType == 'company' ||
        userId == '184' ||
        (userData['role_resources'] ?? '').toString().contains('hr_kurir') ||
        (userData['role_resources'] ?? '').toString().contains('kurir1') ||
        (userData['designation_name'] ?? '').toString().toLowerCase().contains('kurir') ||
        (userData['designation_name'] ?? '').toString().toLowerCase().contains('courier') ||
        (userData['designation_name'] ?? '').toString().toLowerCase().contains('driver');

    return [
      // Pusat Persetujuan (ACC) — hanya untuk Super Admin / Owner
      if (isSuperAdmin)
        AppModule(
          titleKey: 'Pusat Persetujuan (ACC)',
          icon: Icons.verified_user_rounded,
          color: const Color(0xFF10B981),
          categoryKey: 'side_drawer.work',
          pageBuilder: (context, user) => ApprovalHubPage(userData: user),
        ),
      // Telepon Niken — GPT Realtime (hanya Super Admin / Owner)
      if (isSuperAdmin)
        AppModule(
          titleKey: 'Telepon Niken',
          icon: Icons.phone_in_talk_rounded,
          color: const Color(0xFF10B981),
          categoryKey: 'side_drawer.work',
          pageBuilder: (context, user) => NikenPhonePage(userData: user),
        ),
      // Panggil Suara (speaker PC kantor) — hanya untuk Super Admin / Owner
      if (isSuperAdmin)
        AppModule(
          titleKey: 'Panggil Suara',
          icon: Icons.volume_up_rounded,
          color: const Color(0xFFFF9A2E),
          categoryKey: 'side_drawer.work',
          pageBuilder: (context, user) => IntercomSuaraPage(userData: user),
        ),
      // Dengar Speaker PC Kantor — hanya untuk Super Admin / Owner
      if (isSuperAdmin)
        AppModule(
          titleKey: 'Speaker PC Kantor',
          icon: Icons.headphones_rounded,
          color: const Color(0xFFFF9A2E),
          categoryKey: 'side_drawer.work',
          pageBuilder: (context, user) => SpeakerPcPage(userData: user),
        ),
      AppModule(
        titleKey: 'dashboard.quick_menu_rent_plan',
        icon: Icons.house_rounded,
        color: const Color(0xFFFF9A2E),
        permission: 'mobile_rent_plan_enable',
        categoryKey: 'side_drawer.work',
        tabTag: isCustomer ? 'rent_plan' : null,
        pageBuilder: (context, user) => isCustomer
            ? client_rp.RentPlanPage(userData: user)
            : staff_rp.RentPlanPage(userData: user),
      ),
      AppModule(
        titleKey: 'dashboard.quick_menu_todo_list',
        icon: Icons.assignment_rounded,
        color: const Color(0xFFFF9A2E),
        permission: 'mobile_todo_enable',
        categoryKey: 'side_drawer.work',
        pageBuilder: (context, user) => TodoListPage(userData: user),
      ),
      AppModule(
        titleKey: 'dashboard.quick_menu_reminder',
        icon: Icons.alarm_rounded,
        color: const Color(0xFFFF9A2E),
        categoryKey: 'side_drawer.work',
        pageBuilder: (context, user) => ReminderPage(userData: user),
      ),
      AppModule(
        titleKey: 'dashboard.quick_menu_work_log',
        icon: Icons.assignment_turned_in_rounded,
        color: const Color(0xFFFF9A2E),
        permission: 'mobile_worklog_enable',
        categoryKey: 'side_drawer.work',
        pageBuilder: (context, user) => WorkLogPage(userData: user),
      ),
      AppModule(
        titleKey: 'dashboard.quick_menu_quicksend',
        icon: Icons.send_rounded,
        color: const Color(0xFFFF9A2E),
        permission: 'mobile_quicksend_view',
        categoryKey: 'side_drawer.support',
        pageBuilder: (context, user) => QuickSendPage(userData: user),
      ),
      AppModule(
        titleKey: 'dashboard.quick_menu_finance',
        icon: Icons.account_balance_wallet_rounded,
        color: const Color(0xFFFF9A2E),
        permission: 'mobile_finance_enable',
        categoryKey: 'side_drawer.financial',
        pageBuilder: (context, user) => FinancePage(userData: user),
      ),
      AppModule(
        titleKey: 'personal_finance.my_wallet',
        icon: Icons.payments_rounded,
        color: const Color(0xFFFF9A2E),
        permission: 'mobile_personal_finance_enable',
        categoryKey: 'side_drawer.financial',
        pageBuilder: (context, user) => PersonalFinancePage(userData: user),
      ),
      AppModule(
        titleKey: 'dashboard.quick_menu_job_desk',
        icon: Icons.assignment_ind_rounded,
        color: const Color(0xFFFF9A2E),
        permission: 'mobile_jobdesk_view',
        categoryKey: 'side_drawer.work',
        pageBuilder: (context, user) => JobDeskPage(userData: user),
      ),
      AppModule(
        titleKey: 'dashboard.quick_menu_employees',
        icon: Icons.people_alt_rounded,
        color: const Color(0xFFFF9A2E),
        permission: 'mobile_employees_enable',
        categoryKey: 'side_drawer.work',
        pageBuilder: (context, user) => EmployeesPage(userData: user),
      ),
      AppModule(
        titleKey: 'dashboard.quick_menu_creative_idea',
        icon: Icons.lightbulb_rounded,
        color: const Color(0xFFFF9A2E),
        permission: 'creative_idea',
        categoryKey: 'side_drawer.support',
        pageBuilder: (context, user) => CreativeIdeaPage(userData: user),
      ),
      AppModule(
        titleKey: 'dashboard.quick_menu_ai_bot',
        icon: Icons.smart_toy_rounded,
        color: const Color(0xFFFF9A2E),
        categoryKey: 'side_drawer.support',
        pageBuilder: (context, user) => AiBotPage(userData: user),
      ),
      AppModule(
        titleKey: 'dashboard.quick_menu_isn_assistant',
        icon: Icons.assistant_rounded,
        color: const Color(0xFFFF9A2E),
        categoryKey: 'side_drawer.support',
        pageBuilder: (context, user) => AiChatIsnPage(userData: user),
      ),
      AppModule(
        titleKey: 'dashboard.quick_menu_helpdesk',
        icon: Icons.support_agent_rounded,
        color: const Color(0xFFFF9A2E),
        permission: 'mobile_helpdesk_view',
        categoryKey: 'side_drawer.support',
        pageBuilder: (context, user) => HelpdeskListPage(userData: user),
      ),
      AppModule(
        titleKey: 'dashboard.quick_menu_intercom',
        icon: Icons.volume_up_rounded,
        color: const Color(0xFFFF9A2E),
        permission: 'mobile_intercom_view',
        categoryKey: 'side_drawer.support',
        pageBuilder: (context, user) => IntercomPage(userData: user),
      ),
      if (!isCustomer)
        AppModule(
          titleKey: 'main.xin_attendance',
          icon: Icons.calendar_today_rounded,
          color: const Color(0xFFFF9A2E),
          categoryKey: 'main.xin_dashboard',
          tabTag: 'attendance',
          pageBuilder: (context, user) =>
              DashboardPage(userData: user, initialIndex: 1),
        ),
      AppModule(
        titleKey: 'main.xin_profile',
        icon: Icons.person_rounded,
        color: const Color(0xFFFF9A2E),
        categoryKey: 'main.xin_dashboard',
        tabTag: 'profile',
        pageBuilder: (context, user) => ProfilePage(userData: user),
      ),
      if (!isCustomer)
        AppModule(
          titleKey: 'main.xin_payroll',
          icon: Icons.receipt_long_rounded,
          color: const Color(0xFFFF9A2E),
          permission: 'mobile_payroll_enable',
          categoryKey: 'main.xin_dashboard',
          tabTag: 'payroll',
          pageBuilder: (context, user) =>
              DashboardPage(userData: user, initialIndex: 2),
        ),
      AppModule(
        titleKey: 'dashboard.quick_menu_reports',
        icon: Icons.analytics_rounded,
        color: const Color(0xFFFF9A2E),
        permission: 'mobile_reports_enable',
        categoryKey: 'side_drawer.work',
        pageBuilder: (context, user) => ReportsPage(userData: user),
      ),
      if (!isCustomer)
        AppModule(
          titleKey: 'Laporan Kurir',
          icon: Icons.local_shipping_rounded,
          color: const Color(0xFFFF7043),
          permission: isKurirOrAdmin ? null : 'hr_kurir',
          categoryKey: 'side_drawer.work',
          pageBuilder: (context, user) => KurirReportPage(userData: user),
        ),
      AppModule(
        titleKey: 'Proyek',
        icon: Icons.folder_copy_rounded,
        color: const Color(0xFFFF9A2E),
        permission: 'mobile_projects_view',
        categoryKey: 'side_drawer.work',
        pageBuilder: (context, user) => ProjectListPage(userData: user),
      ),
      AppModule(
        titleKey: 'Tugas',
        icon: Icons.task_alt_rounded,
        color: const Color(0xFFFF9A2E),
        permission: 'mobile_tasks_view',
        categoryKey: 'side_drawer.work',
        pageBuilder: (context, user) => TaskListPage(userData: user),
      ),
      AppModule(
        titleKey: 'main.xin_passwords',
        icon: Icons.vpn_key_rounded,
        color: const Color(0xFFFF9A2E),
        permission: 'mobile_pass_account',
        categoryKey: 'side_drawer.work',
        pageBuilder: (context, user) => PasswordListPage(userData: user),
      ),
      AppModule(
        titleKey: 'Notes',
        icon: Icons.sticky_note_2_rounded,
        color: const Color(0xFFFF9A2E),
        permission: 'mobile_notes_enable',
        categoryKey: 'side_drawer.work',
        pageBuilder: (context, user) => NotesPage(userData: user),
      ),
      AppModule(
        titleKey: 'dashboard.quick_menu_crm',
        icon: Icons.campaign_rounded,
        color: const Color(0xFFFF9A2E),
        permission: 'mobile_crm_enable',
        categoryKey: 'side_drawer.work',
        pageBuilder: (context, user) => CrmPage(userData: user),
      ),
      if (!isCustomer)
        AppModule(
          titleKey: 'dashboard.quick_menu_serah_terima_laptop',
          icon: Icons.swap_horiz_rounded,
          color: const Color(0xFFFF9A2E),
          permission: 'mobile_send_laptop_enable',
          categoryKey: 'side_drawer.work',
          pageBuilder: (context, user) => SerahTerimaLaptopPage(userData: user),
        ),
      if (!isCustomer)
        AppModule(
          titleKey: 'Unit Laptop',
          icon: Icons.laptop_rounded,
          color: const Color(0xFFFF9A2E),
          permission: 'mobile_laptop_unit_enable',
          categoryKey: 'side_drawer.work',
          pageBuilder: (context, user) => LaptopUnitsPage(userData: user),
        ),
      if (!isCustomer)
        AppModule(
          titleKey: 'dashboard.quick_menu_scan_barcode_laptop',
          icon: Icons.qr_code_scanner_rounded,
          color: const Color(0xFFFF9A2E),
          permission: 'mobile_scan_barcode_enable',
          categoryKey: 'side_drawer.work',
          pageBuilder: (context, user) => ScanLaptopDetailPage(userData: user),
        ),
    ];
  }
}

