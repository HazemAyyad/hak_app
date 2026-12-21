import 'package:flutter/material.dart';
import '../../../core/localization/app_localization.dart';

const associationEnglish = <String, String>{
  'تم الإرسال': 'Sent',
  'تم التسليم': 'Delivered',
  'تمت القراءة': 'Read',
  'طلب تصحيح': 'Request correction',
  'بانتظار تصحيح المستفيد': 'Awaiting beneficiary correction',
  'طلباتي': 'My requests',
  'خدمات الجمعية': 'Association services',
  'يلزم تصحيح بعض الحقول': 'Correction requested',
  'لا توجد طلبات سابقة حاليًا.': 'You have no previous requests.',
  'لا توجد خدمات متاحة حاليًا.': 'No services are currently available.',
  'قيد المراجعة': 'Under review',

  'عدّل الحقول المحددة ثم أعد إرسال الطلب.':
      'Edit the requested fields, then resubmit.',
  'إعادة إرسال الطلب': 'Resubmit request',

  'تمت المراجعة': 'Reviewed',
  'البحث المتقدم': 'Advanced search',
  'تعديل فلاتر البحث': 'Edit search filters',
  'المدينة أو العنوان': 'City or address',
  'نوع الحالة': 'Case type',
  'الأيتام': 'Orphans',
  'حالات البتر': 'Amputation cases',
  'الحالات المرضية': 'Medical cases',
  'مساكن الجرحى والمرضى': 'Housing for injured and sick people',
  'فئات أخرى': 'Other categories',
  'الفئة': 'Category',
  'عدد الاستفادة من': 'Benefits received from',
  'عدد الاستفادة إلى': 'Benefits received up to',
  'ترتيب النتائج': 'Sort results',
  'الأحدث': 'Newest',
  'الأقل استفادة': 'Fewest benefits',
  'الأكثر استفادة': 'Most benefits',
  'الاسم تصاعديًا': 'Name ascending',
  'الاسم تنازليًا': 'Name descending',
  'تطبيق الفلاتر': 'Apply filters',
  'مسح الفلاتر': 'Clear filters',
  'تصدير النتائج الحالية': 'Export current results',
  'فحص الهويات والاستفادة': 'Check identities and benefits',
  'العمود الأول الاسم والثاني رقم الهوية. يتضمن الكشف عدد الاستفادات وآخر فعالية لأصحاب الطلبات والمرافقين.':
      'The first column contains names and the second contains national IDs. The report includes benefit counts and the latest event for applicants and family members.',
  'تصدير نتيجة الفحص Excel': 'Export check results to Excel',
  'حالة الفعالية': 'Event status',
  'تمت دعوتهم': 'Invited',
  'استلموا الاستفادة': 'Received benefits',
  'حضروا': 'Attended',
  'اعتذروا': 'Excused',
  'لم يحضروا': 'Did not attend',
  'لم يستلموا': 'Did not receive',
  'حالة الحضور': 'Attendance status',
  'الحاضرون': 'Attendees',
  'الغائبون': 'Absent',
  'حالة الاستفادة': 'Benefit status',
  'إجمالي الوجبات الموزعة': 'Total meals distributed',
  'جميع الفعاليات': 'All events',
  'فتح تسجيلات الأضاحي': 'Open Eid sacrifice registration',
  'فتح التسجيل للمستفيدين؟': 'Open registration for beneficiaries?',
  'إغلاق التسجيل للمستفيدين؟': 'Close registration for beneficiaries?',
  "فتح الخريطة": "Open map",
  "تعذر فتح الخريطة": "Unable to open map",
  "تأكيد الاعتذار": "Decline invitation",
  "الرد نهائي ولا يمكنك تغييره بعد التأكيد.":
      "Your response is final and cannot be changed.",
  "أفراد الأسرة": "Family members",
  'كل المستخدمين': 'All users',
  'مفعّل': 'Active',
  'غير مفعّل': 'Inactive',
  'كل الحالات': 'All statuses',
  'إيقاف المشاركة المجتمعية': 'Suspend community participation',
  'استعادة المشاركة': 'Restore participation',
  'محتوى ديني': 'Religious content',
  'جمعية': 'Association',
  'الجمعية والمحتوى الديني': 'Association and religious content',
  'دون قسم مفعّل': 'No enabled area',
  'نوع الحساب': 'Account type',
  'حالة الحساب': 'Account status',
  'كل حالات المشاركة': 'All participation states',
  'المشاركة متاحة': 'Participation available',
  'المشاركة موقوفة': 'Participation suspended',
  'المشاركة المجتمعية': 'Community participation',
  'النتائج المطابقة': 'Matching results',
  'آخر نشاط مسجّل': 'Last recorded activity',
  'غير مسجّل': 'Not recorded',
  'رقم الحساب': 'Account ID',
  'البريد الإلكتروني': 'Email',
  'بريد حساب الجمعية': 'Association account email',
  'رقم الهاتف': 'Phone number',
  'تاريخ التسجيل في التطبيق': 'App registration date',
  'لا يوجد حساب محتوى ديني مرتبط': 'No linked religious account',
  'ابحث بالاسم أو البريد أو الهاتف أو رقم الحساب':
      'Search name, email, phone or account ID',
  'الأعداد تشمل الحسابات المسجّلة، ولا تشمل الزوار دون حساب. آخر نشاط هو آخر استخدام مسجّل للتطبيق.':
      'Counts include registered accounts, excluding guests. Last activity is the latest recorded app use.',
  'رسائل حق': 'Haq messages',
  'قصص حق': 'Haq stories',
  'جدول النشر': 'Publishing schedule',
  'محتوى الرئيسية': 'Home content',
  'مصادر التفسير': 'Tafsir sources',
  'إشعارات الرسائل': 'Publication notifications',
  'حلقات الذكر': 'Dhikr circles',
  'ادعُ معي والتعليقات': 'Pray with me and comments',
  'البلاغات': 'Reports',
  'الأدعية والسنن والأحاديث والرقية':
      'Supplications, sunnah, hadith and ruqyah',
  'التصنيفات وترتيبها': 'Categories and ordering',
  'أذكار المسلم': 'Adhkar',
  'مجموعات الأذكار وترتيبها': 'Adhkar groups and ordering',
  'سكينة': 'Sakinah',
  'بماذا تشعر؟': 'How do you feel?',
  'رمضان': 'Ramadan',
  'التسجيلات والأصوات': 'Recordings and audio',
  'حسابات التطبيق': 'App accounts',
  'المساعد': 'Assistant',
  'باكج حق والاشتراكات': 'Haq package and subscriptions',
  'إعدادات المساعد': 'Assistant settings',
  'اللغات والترجمات ومصادر القرآن والأحاديث':
      'Languages, translations and Quran and hadith sources',
  'فريق الإدارة والصلاحيات': 'Administration team and permissions',
  'سجل العمليات': 'Activity log',
  'الإعدادات العامة': 'General settings',
  "تقارير استخدام التطبيق": "App usage reports",
  "الحسابات المرتبطة والنشاط والتنزيلات":
      "Linked accounts, activity and downloads",
  "البحث في الإدارة": "Search administration",
  "الانتقال إلى حق": "Open Haq",
  "إعادة المحاولة": "Retry",
  "لا توجد أقسام جمعية متاحة ضمن صلاحيات حسابك.":
      "No association sections are available with your current permissions.",
  "هذه الجلسة لا تملك صلاحية إدارة الجمعية.":
      "This account does not have permission to manage the association.",
  "يحتاج حسابك إلى نطاق فئات في الجمعية.":
      "Your account needs access to at least one association category.",
  "تهيئة بيانات الجمعية على الخادم غير مكتملة.":
      "The association setup on the server is incomplete.",
  "خدمات الجمعية غير متاحة لهذا الحساب أو غير مفعّلة.":
      "Association services are disabled or unavailable to this account.",
  "مساحة الجمعية": "Association workspace",
  "المستفيدون والخدمات والفعاليات": "Beneficiaries, services and events",
  "مساحة التواصل": "Communication workspace",
  "الإشعارات والدردشة والدعم الفني":
      "Notifications, chat and technical support",
  "الموظفون والصلاحيات وإعدادات النظام":
      "Staff, permissions and system settings",
  "نظرة عامة": "Overview",
  "كل إجراء في مكانه، وأولوياتك أمامك":
      "Your actions and priorities in one place",
  "بانتظار إجراء": "Awaiting action",
  "محادثات وتذاكر": "Conversations and tickets",
  "عمليات معلقة": "Pending operations",
  "رسالة جديدة": "New message",
  "إشعار موجه": "Targeted notification",
  "يحتاج متابعتك": "Needs your attention",
  "اختصارات": "Shortcuts",
  "لا توجد اختصارات متابعة ضمن صلاحياتك الحالية.":
      "No follow-up shortcuts are available with your current permissions.",
  "مساحة التطبيق": "Application workspace",
  "المحتوى والمجتمع وخدمات التطبيق": "Content, community and app services",
  "قيد التجهيز": "Being prepared",
  "هذه الخدمة قيد التجهيز داخل التطبيق، ولا يمكن تنفيذ إجراءات منها حاليًا.":
      "This service is being prepared in the app. Actions are currently unavailable.",
  "ابحث في أقسام الإدارة…": "Search administration sections…",
  "إغلاق البحث": "Close search",

  "الرئيسية": "Home",
  "التطبيق": "Application",
  "الإدارة": "Administration",
  "القرآن الكريم": "Quran",
  "السور والآيات والتفاسير والقراء": "Surahs, verses, tafsir and reciters",
  "رسائل وقصص حق": "Haq messages and stories",
  "نشر الإدارة ومراجعة مشاركات المستخدمين":
      "Staff publishing and community review",
  "المكتبة الدينية": "Religious library",
  "الأدعية والأحاديث والسنن والرقية والأسماء":
      "Supplications, hadith, sunnah, ruqyah and names",
  "الأذكار وسكينة والرئيسية": "Adhkar, Sakinah and home content",
  "المحتوى والمجموعات والمشاعر ورمضان": "Content, groups, moods and Ramadan",
  "الصوتيات ومصادر القرآن": "Audio and Quran sources",
  "الأذان والتلاوات والتنبيهات والتفسير":
      "Adhan, recitations, reminders and tafsir",
  "اللغات والترجمات": "Languages and translations",
  "ترجمة الواجهة والمحتوى ومراجعة المصادر":
      "Interface and content translation and source review",
  "مجتمع حق": "Haq community",
  "الحلقات والتعليقات والبلاغات": "Circles, comments and reports",
  "المساعد والاشتراكات": "Assistant and subscriptions",
  "الاستخدام والميزانية وحالة الخدمات": "Usage, budgets and service status",
  "المستفيدون": "Beneficiaries",
  "الملفات وأفراد الأسرة وملاحظات الموظفين":
      "Profiles, family members and staff notes",
  "الطلبات والموافقات": "Requests and approvals",
  "طلبات الخدمات ومراجعتها واتخاذ القرار":
      "Service requests, review and decisions",
  "النماذج والخدمات": "Forms and services",
  "النماذج والحقول والفئات المستهدفة": "Forms, fields and audience categories",
  "الفئات والأكواد": "Categories and codes",
  "فئات متعددة للمستفيد وخدماتها": "Beneficiary categories and services",
  "الفعاليات والدعوات": "Events and invitations",
  "الفعاليات والترشيح ومتابعة الدعوات":
      "Events, selection and invitation tracking",
  "الحضور والتسليم": "Attendance and delivery",
  "مسح الرمز وتسجيل الحضور والتسليم":
      "Scan codes and record attendance and delivery",
  "تقارير الجمعية": "Association reports",
  "الدعوات والحضور والاستفادة والتصدير":
      "Invitations, attendance, assistance and exports",
  "بقية خدمات الجمعية": "Other association services",
  "البرامج ورمضان والتوظيف والمناطق والدفعات":
      "Programs, Ramadan, recruitment, regions and payments",
  "الإشعارات الموجهة": "Targeted notifications",
  "إنشاء وإرسال وجدولة ومتابعة التأكيد":
      "Compose, send, schedule and track confirmations",
  "الدردشة": "Chat",
  "محادثات المستفيدين والموظفين والمجموعات":
      "Beneficiary, staff and group conversations",
  "الدعم الفني": "Technical support",
  "تذاكر مستقلة حسب اختصاص الموظف": "Separate tickets by staff specialty",
  "سجل المكالمات": "Call history",
  "اتصالات الموظفين بالمستفيدين": "Staff calls to beneficiaries",
  "الموظفون والصلاحيات": "Staff and permissions",
  "فريق الإدارة ونطاق وصول كل عضو": "Staff and each member’s access scope",
  "الحسابات والأجهزة": "Accounts and devices",
  "حسابات التطبيق وحالة الوصول للمجتمع": "App accounts and community access",
  "إعدادات النظام": "System settings",
  "إعدادات عرض المصادر والحواشي": "Source links and footnote visibility",
  "سجل التدقيق والمسح": "Audit and scan history",
  "متابعة إجراءات فريق إدارة التطبيق": "Track app administration actions",
  "عمليات معلقة ونتائج المزامنة والتعارضات":
      "Pending operations, synchronization results and conflicts",
  "تقارير الاستخدام": "Usage reports",
  "تحديث المؤشرات": "Refresh metrics",
  "كل الأقسام الحالية المحفوظة": "All preserved sections",
  "فتح": "Open",
  "ما في أقسام مطابقة للبحث": "No matching sections",
  "مساحة الإدارة": "Administration workspace",

  'هاتف التواصل': 'Contact phone',
  'بريد التواصل': 'Contact email',
  'تعليمات الدعم بالعربية': 'Support instructions in Arabic',
  'تعليمات الدعم بالإنجليزية': 'Support instructions in English',
  'حسابات التطبيق النشطة': 'Active app accounts',
  'حسابات مرتبطة بالجمعية': 'Accounts linked to the association',
  'حسابات مرتبطة بالمحتوى الديني': 'Accounts linked to religious content',
  'حسابات تجمع الجمعية والمحتوى الديني': 'Accounts linked to both areas',
  'نشط خلال نافذة الاتصال الحالية': 'Active during the presence window',
  'حسابات استخدمت التطبيق اليوم': 'Accounts active today',
  'أجهزة مرتبطة غير مفصولة': 'Linked devices',
  'تنزيلات متاجر التطبيقات': 'App store downloads',
  'الربط مهيأ': 'Configured',
  'الربط غير مهيأ': 'Not configured',
  'لم يُسجّل تشغيل بعد': 'No run recorded yet',
  'غير متاح': 'Unavailable',
  'مفتوح': 'Unlimited',
  'مسجل': 'Registered',
  'غير مسجل': 'Not registered',
  'ربط إشعارات الهاتف': 'Phone push notifications',
  'آخر معالجة للمرفقات': 'Last attachment processing run',
  'آخر معالجة للإشعارات': 'Last notification processing run',
  'اسم الجهاز': 'Device name',
  'النظام': 'Platform',
  'الحالة': 'Status',
  'آخر ظهور': 'Last seen',
  'تاريخ الربط': 'Linked at',
  'تاريخ الفصل': 'Revoked at',
  'جلسات مرتبطة بهذا الجهاز': 'Sessions linked to this device',
  'حد أجهزة الحساب': 'Account device limit',
  'تسجيل إشعارات الهاتف': 'Push registration',
  'مراجعة': 'Review',
  'إعادة تفعيل': 'Reactivate',
  'إتمام': 'Complete',
  'حذف': 'Delete',
  'استعادة': 'Restore',
  'حذف نهائي': 'Permanently delete',
  'سبب الحذف النهائي': 'Reason for permanent deletion',
  'سيُحذف ملف المستفيد وحسابه المرتبط نهائيًا. لا يمكن التراجع.':
      'The beneficiary record and its linked account will be permanently deleted. This cannot be undone.',
  'رفع منع الإرسال': 'Remove sending restriction',
  'مسجّل في كشف الكراسي السابق': 'Listed in the previous wheelchair register',
  'لا يوجد سجل في كشف الكراسي السابق':
      'No entry in the previous wheelchair register',
  'تسجيل دعوة حضور': 'Record attendance invitation',
  'تأكيد الحضور': 'Confirm attendance',
  'تأكيد الاستفادة': 'Confirm assistance',
  'تأكيد الاستلام': 'Confirm receipt',
  'اختر القرار': 'Choose a decision',
  'هذا الحقل مطلوب': 'This field is required',
  'أدخل سببًا أوضح': 'Enter a clearer reason',
  'القرار': 'Decision',
  'تستحق': 'Eligible',
  'لا تستحق': 'Not eligible',
  'سبب فك الارتباط': 'Unlink reason',
  'لم يُربط مصدر قياس المتاجر. عدد الحسابات والأجهزة لا يمثل عدد التنزيلات.':
      'Store analytics are not connected. Account and device counts do not represent downloads.',
  "آخر إشعارات محفوظة — تتحدث الحالة عند الاتصال.":
      "Saved notifications. Status updates when connected.",
  "آخر بيانات محفوظة من الدعوات.": "Last saved invitation data.",
  "آخر بيانات محفوظة — يمكنك إكمال المسودة محليًا، ويحتاج الإرسال النهائي اتصالًا.":
      "Saved data. You can complete the draft offline; final submission requires a connection.",
  "أسماء الأعمدة المقبولة": "Accepted column names",
  "أعتذر عن الحضور": "I cannot attend",
  "أنثى": "Female",
  "إرسال الطلب": "Submit request",
  "إزالة العملية المحلية بعد مراجعتها":
      "Remove the local operation after review",
  "إشعار المستفيد بالتسليم": "Notify the beneficiary of delivery",
  "إشعار داخل حساب التطبيق": "Notification in the app account",
  "إشعارات حسابي": "My notifications",
  "إضافة": "Add",
  "إضافة أو تغيير الصورة": "Add or change photo",
  "إضافة حقل": "Add field",
  "إضافة سجلات جديدة": "Create new records",
  "إلغاء": "Cancel",
  "إلغاء الفترة": "Clear date range",
  "إلغاء المسودة وإعادة تحميل الملف": "Discard draft and reload profile",
  "إنشاء": "Create",
  "احتفاظ": "Keep",
  "اختر كشف CSV أو Excel. الصف الأول أسماء الأعمدة، والبيانات في الورقة الأولى. افحص المعاينة قبل التأكيد.":
      "Choose a CSV or Excel sheet. Use column names in the first row and data in the first worksheet. Review the preview before confirming.",
  "اختيار الفعالية": "Select event",
  "اختيار مرفق": "Choose attachment",
  "استثناء مصرح — تسليم دون حضور":
      "Authorized exception: delivery without attendance",
  "استهداف الدعوات ومعاينتها": "Target and preview invitations",
  "استهداف دعوات الفعالية": "Event invitation audience",
  "استُعيدت مسودة تعديلك من هذا الجهاز. إذا تغيّر الملف أو انتهى تفويض التصحيح، يطلب الحفظ مراجعة التغييرات.":
      "Your draft was restored from this device. If the profile changed or correction access expired, review the changes before saving.",
  "اسم الحقل بالإنجليزية": "Field label in English",
  "اسم الحقل بالعربية *": "Field label in Arabic *",
  "اعتماد الحقل": "Apply field",
  "اعرض الرمز للموظف المخوّل عند الحضور أو استلام المساعدة.":
      "Show this code to authorized staff when attending or collecting assistance.",
  "افتح أحدث نسخة من السجل لمقارنة التغيير قبل إرساله مجددًا. يمكنك الاحتفاظ بهذه العملية إلى حين مراجعتها.":
      "Open the latest record and compare your changes before submitting again. You can keep this operation until you review it.",
  "الإرسال غير متاح حاليًا لهذه المحادثة. يبقى السجل محفوظًا.":
      "Sending is currently unavailable in this conversation. Its history is retained.",
  "الإشعار الموجه": "Targeted notification",
  "البحث بالاسم أو الهوية": "Search by name or national ID",
  "البحث بالاسم أو الهوية أو الهاتف": "Search by name, national ID or phone",
  "البحث ضمن التقرير": "Search this report",
  "البحث والاختيار": "Search and select",
  "التالي": "Next",
  "التحقق من الدعوة": "Check invitation",
  "التواصل": "Communication",
  "الجمعية": "Association",
  "الجميع": "Everyone",
  "الجنس": "Gender",
  "الحالة — فارغ لجميع الحالات": "Status: leave empty for all statuses",
  "الحسابات التي استخدمت التطبيق خلال آخر 14 يومًا":
      "Accounts active during the last 14 days",
  "الحقول": "Fields",
  "الخيارات — كل خيار في سطر": "Options: one per line",
  "السابق": "Previous",
  "السجلات المحذوفة — الاستعادة حسب الصلاحية":
      "Deleted records: restoration requires permission",
  "السعة — فارغ دون حد": "Capacity: leave empty for no limit",
  "السماح بالتواصل": "Allow communication",
  "السماح للمستفيد بتصحيح حقول محددة":
      "Allow the beneficiary to correct selected fields",
  "الصفحة التي يفتحها الإشعار": "Notification destination",
  "الصورة الشخصية في التطبيق": "Profile photo in the app",
  "العدد يتجاوز سعة الفعالية. ضيّق الفلاتر وأعد المعاينة.":
      "The audience exceeds event capacity. Narrow the filters and preview again.",
  "العمليات محفوظة لهذا الحساب على الجهاز. لا تُحتسب العملية في الخادم إلا بعد نجاح المزامنة. التعارضات تبقى للمراجعة.":
      "Operations are saved for this account on this device. They are confirmed only after successful synchronization. Conflicts remain for review.",
  "العمليات محفوظة ومشفرة لهذا الحساب على هذا الجهاز. تبقى التعديلات المتعارضة للمراجعة.":
      "Operations are encrypted for this account on this device. Conflicting changes remain for review.",
  "العنوان بالإنجليزية": "Title in English",
  "العنوان وأرقام التواصل متاحة مباشرة. الحقول التي تختارها هنا متاحة للتصحيح مرة واحدة بعد الحفظ.":
      "Address and contact numbers can be edited directly. Fields selected here can be corrected once after saving.",
  "الفئات المستهدفة": "Target categories",
  "الفعاليات والمدعوون": "Events and invitees",
  "الفعالية غير نشطة الآن.": "This event is not active now.",
  "القسم المختص": "Responsible team",
  "الكل": "All",
  "المحافظة — فارغ للجميع": "Governorate: leave empty for all",
  "المدينة — فارغ للجميع": "City: leave empty for all",
  "المستلمون": "Recipients",
  "المسح بالكاميرا متاح على الهاتف. استخدم البحث اليدوي على هذا الجهاز.":
      "Camera scanning is available on phones. Use manual search on this device.",
  "المعاينة تستبعد المدعوين سابقًا ومن عليهم حظر أو ملاحظات. الاعتذار أو عدم الرد لا يرسل دعوات بديلة تلقائيًا.":
      "The preview excludes previously invited people and those with sending restrictions or notes. Declining or not replying does not automatically trigger replacement invitations.",
  "المعاينة تعرض أول 20 سجلًا. التصدير يشمل كل النتائج المطابقة ضمن صلاحياتك، وقد يتغير الكشف إذا عُدّلت البيانات.":
      "The preview shows the first 20 records. Export includes all matching records within your permissions. Changes to the data may change the export.",
  "الموقع الجغرافي إلزامي عند الإرسال النهائي":
      "Location is required for final submission",
  "الموقع الجغرافي مطلوب عند الإرسال النهائي. سيطلب التطبيق إذنك لتحديد موقع الإرسال.":
      "Final submission requires your location. The app will ask for location permission.",
  "انتهى الوصول لهذه الجلسة. أعد التحقق من حسابك.":
      "This session no longer has access. Verify your account again.",
  "بانتظار المزامنة": "Waiting to sync",
  "اختيار الموقع على الخريطة": "Choose a location on the map",
  "تأكيد الموقع": "Confirm location",
  "اختيار من المعرض": "Choose from gallery",
  "تغيير الصورة": "Change photo",
  "تحتاج إجراء": "Needs action",
  "لا توجد طلبات تحتاج إجراء الآن.": "No requests need action right now.",
  "إرسال الطلب؟": "Submit request?",
  "راجع إجاباتك قبل الإرسال. لكل مستفيد طلب نهائي واحد لهذا النموذج.":
      "Review your answers before submitting. Each beneficiary can submit one final request for this form.",
  "الميكروفون مكتوم": "Microphone muted",
  "مكالمة واردة": "Incoming call",
  "مكالمة فائتة": "Missed call",
  "السماح للمستفيد ببدء المكالمات": "Allow the beneficiary to start calls",
  "التقاط صورة": "Take a photo",
  "التذكرة الحالية": "Current ticket",
  "التذاكر السابقة": "Previous tickets",
  "تذكرة مفتوحة": "Open ticket",
  "عرض التذكرة": "View ticket",
  "بحث واختيار": "Search and select",
  "تأكيد": "Confirm",
  "تأكيد إنشاء الدعوات": "Confirm invitations",
  "تأكيد الإرسال": "Confirm sending",
  "تأكيد الاستيراد": "Confirm import",
  "تحديث حسب الهوية وإضافة الجديد":
      "Update by national ID and create new records",
  "تحديد حسابات بعينها": "Select specific accounts",
  "تحديد موقعي الحالي": "Get my current location",
  "تحقق من الإرسال السابق": "Check previous submission",
  "تحقق من تسجيل الدخول للوصول إلى ملفاتك.":
      "Verify your sign-in to access your records.",
  "تذكرة دعم جديدة": "New support ticket",
  "تسجيل دعوة يدويًا دون إشعار":
      "Record a manual invitation without notification",
  "تصميم نموذج خدمة": "Service form designer",
  "تظهر أول 100 مشكلة. صحح الكشف ثم أعد فحصه.":
      "Showing the first 100 issues. Correct the sheet and inspect it again.",
  "تعديل الإجابات بواسطة الموظف": "Staff answer correction",
  "تعديل الإعدادات بانتظار المزامنة. تابع نتيجته من طابور المزامنة.":
      "Settings changes are waiting to sync. Check the synchronization queue for the result.",
  "تعذّرت معاينة الصورة. يمكنك حفظ المرفق.":
      "Image preview is unavailable. You can save the attachment.",
  "تعرض نسخة محفوظة من ملفك. يعتمد الخادم التغييرات بعد الاتصال.":
      "Showing a saved copy of your profile. Changes are confirmed after connecting.",
  "تعليقك — اختياري": "Your comment: optional",
  "تعليمات للمستفيد": "Instructions for the beneficiary",
  "تفاصيل الجهاز": "Device details",
  "تفويض تواصل المستفيد": "Beneficiary communication access",
  "تقييم الخدمة": "Rate the service",
  "تم تسليم المساعدة": "Assistance delivered",
  "تنزيل / مشاركة كشف CSV": "Download / share CSV",
  "تُطبَّق الفلاتر معًا. يظل نطاق الصلاحيات هو الحد الأقصى للاستهداف.":
      "All filters apply together. Your permissions set the maximum audience scope.",
  "جارٍ تنزيل المرفق والتحقق منه…": "Downloading and verifying attachment…",
  "حالة الجهاز": "Device status",
  "حالة الخدمات": "Service status",
  "حالة النموذج": "Form status",
  "حذف العملية المحلية": "Remove local operation",
  "حفظ أو مشاركة المرفق": "Save or share attachment",
  "حفظ الإعدادات": "Save settings",
  "حفظ التفويض": "Save access",
  "حفظ التقييم": "Save rating",
  "حفظ تعديلاتي": "Save my changes",
  "حفظ مسودة": "Save draft",
  "حقل مطلوب": "Required field",
  "حمّل قائمة الفعالية قبل بدء العمل دون اتصال. تُحفظ الملفات مشفرة لهذا الحساب فقط.":
      "Download the event list before working offline. Data is encrypted for this account only.",
  "حُفظ إجراء التفويض.": "Access change saved.",
  "حُفظ التعديل للمزامنة عند الاتصال.": "Changes saved to sync when connected.",
  "حُفظ الرد للمزامنة عند الاتصال.": "Reply saved to sync when connected.",
  "حُفظ طلب فتح المحادثة. تظهر بعد تأكيد المزامنة.":
      "Conversation request saved. It appears after synchronization is confirmed.",
  "حُفظت المسودة للمزامنة. افتحها بعد الاتصال لمعاينة المستلمين وإرسالها.":
      "Draft saved to sync. Open it after connecting to preview recipients and send.",
  "خدمات الجمعية وطلباتي": "Association services and my requests",
  "دعواتي واستفادتي": "My invitations and assistance",
  "دون اتصال — الاعتماد النهائي بعد المزامنة.":
      "Offline: final confirmation follows synchronization.",
  "ذكر": "Male",
  "رابط داخلي محفوظ": "Saved internal link",
  "رسائل أقدم": "Older messages",
  "رفض": "Reject",
  "رقم الهوية أو الرمز — بحث يدوي": "National ID or code: manual search",
  "سأحضر": "I will attend",
  "سبب الإجراء *": "Reason *",
  "سبب الإجراء / رسالة للمستفيد": "Reason / message to beneficiary",
  "سبب التسليم دون حضور *": "Reason for delivery without attendance *",
  "سبب التفويض أو الإيقاف *": "Reason for granting or revoking access *",
  "سبب السحب *": "Withdrawal reason *",
  "سبب سحب الدعوة *": "Invitation withdrawal reason *",
  "سبب فتح الحقول أو إيقافها *": "Reason for opening or closing fields *",
  "ستُحفظ العملية على الجهاز ويعتمدها الخادم بعد الاتصال.":
      "The operation will be saved on the device and confirmed after connecting.",
  "سحب الإشعار": "Withdraw notification",
  "سحب الإشعار وإيقاف التذكيرات": "Withdraw notification and stop reminders",
  "سحب الدعوة": "Withdraw invitation",
  "سحب الدعوة يدويًا": "Withdraw invitation manually",
  "سيُعاد التفعيل لمدة 24 ساعة من الآن.":
      "The event will be reactivated for 24 hours from now.",
  "طابور المزامنة": "Synchronization queue",
  "طريقة الاستيراد": "Import mode",
  "طريقة الدعوة": "Invitation channel",
  "طلب تأكيد الاستلام": "Require receipt confirmation",
  "طلب تصحيح حقول محددة": "Request corrections to selected fields",
  "طلب فك الارتباط بانتظار المزامنة. لم يُؤكَّد فصل الجهاز بعد.":
      "The unlink request is waiting to sync. Device revocation has not been confirmed yet.",
  "عرض الصورة المرفقة": "View attached photo",
  "عرض المرفق المحفوظ": "View saved attachment",
  "عملياتي المعلقة": "My pending operations",
  "عنوان الإشعار *": "Notification title *",
  "عنوان النموذج بالعربية *": "Form title in Arabic *",
  "عينة من الصفوف الصالحة:": "Sample valid rows:",
  "فئات السجلات الجديدة": "Categories for new records",
  "فئات الموظفين المراجعين": "Reviewer categories",
  "فتح التذكرة": "Open ticket",
  "فتح الصفحة المرتبطة": "Open linked page",
  "فتح حقول لتصحيح المستفيد": "Open fields for beneficiary correction",
  "فحص ومعاينة": "Inspect and preview",
  "فك ارتباط الجهاز": "Unlink device",
  "قائمة محفوظة دون اتصال": "Saved offline list",
  "قبول": "Approve",
  "قرار المراجعة": "Review decision",
  "قيد المعالجة — تحقق من المرفق": "Processing: check attachment",
  "لا توجد إشعارات لهذا الحساب.": "No notifications for this account.",
  "لا توجد خدمات متاحة أو طلبات سابقة حاليًا.":
      "No available services or previous requests.",
  "لا توجد دعوات مسجّلة لك حاليًا.":
      "No invitations are currently registered for you.",
  "لا توجد سجلات مطابقة.": "No matching records.",
  "لا توجد عمليات معلقة.": "No pending operations.",
  "لا توجد محادثات هنا.": "No conversations here.",
  "لا توجد نتائج مطابقة.": "No matching results.",
  "لم يصل تأكيد الإرسال السابق. تحقّق من نتيجته قبل تعديل الطلب أو إرساله مجددًا.":
      "The previous submission has not been confirmed. Check its result before editing or submitting again.",
  "ما زال المرفق قيد المعالجة.": "The attachment is still processing.",
  "محادثة جديدة": "New conversation",
  "مراجعة العملية المحفوظة": "Review saved operation",
  "مراجعة طلب خدمة": "Review service request",
  "مرتبط": "Linked",
  "مستفيدون محددون": "Specific beneficiaries",
  "مستفيدون مستثنون من منع الإرسال":
      "Beneficiaries exempted from sending restrictions",
  "مسح رمز المستفيد": "Scan beneficiary code",
  "مسودة": "Draft",
  "معاينة الإشعار والمستلمين": "Preview notification and recipients",
  "معاينة الصورة": "Preview image",
  "معاينة المستلمين والإرسال": "Preview recipients and send",
  "معاينة المستهدفين والسعة": "Preview audience and capacity",
  "مغلق": "Closed",
  "مفصول": "Revoked",
  "ملفي لدى الجمعية": "My association profile",
  "منشور": "Published",
  "موضوع المشكلة *": "Issue subject *",
  "موعد إغلاق الاستقبال": "Submission closing time",
  "موعد الإرسال": "Sending time",
  "موعد بدء الاستقبال": "Submission opening time",
  "نسخة محفوظة دون اتصال.": "Saved offline copy.",
  "نسخة محفوظة دون اتصال. الرسائل الجديدة تتزامن عند عودة الاتصال.":
      "Offline copy. New messages sync when connectivity returns.",
  "نسخة محفوظة دون اتصال. قد تتغير البيانات عند المزامنة.":
      "Saved offline copy. Data may change after synchronization.",
  "نص الإشعار بالعربية *": "Notification body in Arabic *",
  "نوع الإجابة": "Answer type",
  "يلتقط التطبيق موقع الإرسال الفعلي بعد إذن المستفيد.":
      "The app captures the actual submission location with the beneficiary’s permission.",
  "يلزم تأكيد إدراج كل شخص مستثنى من منع الإرسال:":
      "Confirm including each person exempted from sending restrictions:",
  "يمكنك تعديل العنوان وأرقام التواصل مباشرة. أي حقل إضافي يحتاج أن تفتحه الإدارة للتصحيح.":
      "You can edit your address and contact numbers directly. Staff must open any additional fields for correction.",
};

String associationText(BuildContext context, String arabic) =>
    LocalizationScope.maybeOf(context)?.code == 'en'
    ? associationEnglish[arabic] ?? arabic
    : arabic;

bool associationEnglishSelected(BuildContext context) =>
    LocalizationScope.maybeOf(context)?.code == 'en';

String associationFieldLabel(BuildContext context, Map field) {
  final english = '${field['label_en'] ?? ''}';
  return associationEnglishSelected(context) && english.isNotEmpty
      ? english
      : associationText(context, '${field['label'] ?? field['key'] ?? ''}');
}

class AssociationText extends StatelessWidget {
  const AssociationText(
    this.data, {
    super.key,
    this.style,
    this.textAlign,
    this.maxLines,
    this.overflow,
    this.textDirection,
    this.softWrap,
    this.semanticsLabel,
  });
  final String data;
  final TextStyle? style;
  final TextAlign? textAlign;
  final int? maxLines;
  final TextOverflow? overflow;
  final TextDirection? textDirection;
  final bool? softWrap;
  final String? semanticsLabel;
  @override
  Widget build(BuildContext context) => Text(
    associationText(context, data),
    style: style,
    textAlign: textAlign,
    maxLines: maxLines,
    overflow: overflow,
    textDirection: textDirection,
    softWrap: softWrap,
    semanticsLabel: semanticsLabel,
  );
}
