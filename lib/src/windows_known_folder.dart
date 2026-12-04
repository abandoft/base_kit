// The public names follow the FOLDERID names in the Windows SDK.
// ignore_for_file: constant_identifier_names

String normalizeKnownFolderId(String identifier) {
  final id = identifier.startsWith('{') && identifier.endsWith('}')
      ? identifier.substring(1, identifier.length - 1)
      : identifier;
  if (!RegExp(
    r'^[\da-fA-F]{8}(?:-[\da-fA-F]{4}){3}-[\da-fA-F]{12}$',
  ).hasMatch(id)) {
    throw ArgumentError.value(
      identifier,
      'identifier',
      'Expected a Known Folder GUID',
    );
  }
  return '{$id}';
}

/// Windows Known Folder identifiers for use with `getWindowsKnownFolder`.
/// See the [Windows folder IDs](https://learn.microsoft.com/windows/win32/shell/knownfolderid).
abstract final class WindowsKnownFolder {
  /// Administrative tool shortcuts in the current user's Start menu.
  static const String AdminTools = '{724EF170-A42D-4FEF-9F26-B60E846FBA4F}';

  /// Staging area for files waiting to be written to an optical disc.
  static const String CDBurning = '{9E52AB10-F80D-49DF-ACB8-4330F5687855}';

  /// Administrative tool shortcuts shared by all users.
  static const String CommonAdminTools =
      '{D0384E7D-BAC3-4797-8F14-CBA229B392B5}';

  /// Program shortcuts shown in every user's Start menu.
  static const String CommonPrograms = '{0139D44E-6AFE-49F2-8690-3DAFCAE6FFB8}';

  /// The Start menu folder shared by all users.
  static const String CommonStartMenu =
      '{A4115719-D62E-491D-AA7C-E74B8BE3B067}';

  /// Shortcuts launched at sign-in for every user.
  static const String CommonStartup = '{82A5EA35-D9CD-47C5-9629-E15D2F714E6E}';

  /// Document templates available to all users.
  static const String CommonTemplates =
      '{B94237E7-57AC-4347-9151-B08C6C32D1F7}';

  /// The virtual This PC shell folder, which has no filesystem path.
  static const String ComputerFolder = '{0AC0837C-BBF8-452A-850D-79D08E667CA7}';

  /// The virtual Network Connections folder for network adapters.
  static const String ConnectionsFolder =
      '{6F0CD92B-2E97-45D1-88FF-B0D186B8DEDD}';

  /// The virtual shell folder that contains Control Panel items.
  static const String ControlPanelFolder =
      '{82A74AEB-AEB4-465C-A014-D097EE346D63}';

  /// The current user's legacy Internet Explorer cookie storage.
  static const String Cookies = '{2B0F765D-C0E9-4171-908E-08A611B84FF6}';

  /// Files and shortcuts on the current user's desktop.
  static const String Desktop = '{B4BFCC3A-DB2C-424C-B029-7FE99A87C641}';

  /// The current user's Documents folder.
  static const String Documents = '{FDD39AD0-238F-46AF-ADB4-6C85480369C7}';

  /// The current user's Downloads folder.
  static const String Downloads = '{374DE290-123F-4565-9164-39C4925E467B}';

  /// The current user's saved Internet shortcuts.
  static const String Favorites = '{1777F761-68AD-4D8A-87BD-30B759FA33DD}';

  /// The Windows directory for installed system fonts.
  static const String Fonts = '{FD228CB7-AE11-4AE3-864C-16F3910AB8FE}';

  /// The current user's legacy browser history folder.
  static const String History = '{D9DC8A3B-B784-432E-A781-5A1130A75963}';

  /// The current user's temporary Internet files.
  static const String InternetCache = '{352481E8-33BE-4251-BA85-6007CAEDCF9D}';

  /// The virtual Internet shell folder, which has no filesystem path.
  static const String InternetFolder = '{4D9F7874-4E0C-4904-967B-40B0D20C3E4B}';

  /// Application data kept on this computer for the current user.
  static const String LocalAppData = '{F1B32785-6FBA-4FCF-9D55-7B8E7F157091}';

  /// The current user's Music folder.
  static const String Music = '{4BD8D571-6D19-48D3-BE97-422220080E43}';

  /// Network resource shortcuts saved in the current user's profile.
  static const String NetHood = '{C5ABBF53-E17F-4121-8900-86626FC2C973}';

  /// The virtual Network shell folder for browsing computers and shares.
  static const String NetworkFolder = '{D20BEEC4-5CA8-4905-AE3B-BF251EA09B53}';

  /// The current user's Pictures folder.
  static const String Pictures = '{33E28130-4E1E-4676-835A-98395C3BC3BB}';

  /// Printer shortcuts saved in the current user's profile.
  static const String PrintHood = '{9274BD8D-CFD1-41C3-B35E-B13F55A758F4}';

  /// The virtual shell folder that lists installed printers.
  static const String PrintersFolder = '{76FC4E2D-D6AD-4519-A663-37BD56068185}';

  /// The root of the current user's profile.
  static const String Profile = '{5E6C858F-0E22-4760-9AFE-EA3317B67173}';

  /// Application data shared by users of this computer.
  static const String ProgramData = '{62AB5D82-FDC1-4DC3-A9DD-070D1D495D97}';

  /// The Program Files directory selected for the calling process.
  static const String ProgramFiles = '{905e63b6-c1bf-494e-b29c-65b732d3d21a}';

  /// Shared program components for the calling process architecture.
  static const String ProgramFilesCommon =
      '{F7F1ED05-9F6D-47A2-AAAE-29D317C6F066}';

  /// The Common Files directory for 64-bit program components.
  static const String ProgramFilesCommonX64 =
      '{6365D5A7-0F0D-45e5-87F6-0DA56B6A4F7D}';

  /// The Common Files directory for 32-bit program components.
  static const String ProgramFilesCommonX86 =
      '{DE974D24-D9C6-4D3E-BF91-F4455120B917}';

  /// The Program Files directory for 64-bit applications.
  static const String ProgramFilesX64 =
      '{6D809377-6AF0-444b-8957-A3773F02200E}';

  /// The Program Files directory for 32-bit applications.
  static const String ProgramFilesX86 =
      '{7C5A40EF-A0FB-4BFC-874A-C0F2E0B9FA8E}';

  /// Program shortcuts in the current user's Start menu.
  static const String Programs = '{A77F5D77-2E2B-44C3-A6A2-ABA601054A51}';

  /// Files and shortcuts displayed on every user's desktop.
  static const String PublicDesktop = '{C4AA340D-F20F-4863-AFEF-F87EF2E6BA25}';

  /// Documents shared through the Public profile.
  static const String PublicDocuments =
      '{ED4824AF-DCE4-45A8-81E2-FC7965083634}';

  /// Music shared through the Public profile.
  static const String PublicMusic = '{3214FAB5-9757-4298-BB61-92A9DEAA44FF}';

  /// Pictures shared through the Public profile.
  static const String PublicPictures = '{B6EBFB86-6907-413C-9AF7-4FC2ABF07CC5}';

  /// Videos shared through the Public profile.
  static const String PublicVideos = '{2400183A-6185-49FB-A2D8-4A392A602BA3}';

  /// Shortcuts to items recently opened by the current user.
  static const String Recent = '{AE50C081-EBD2-438A-8655-8A092E34987A}';

  /// The virtual Recycle Bin that collects deleted items across drives.
  static const String RecycleBinFolder =
      '{B7534046-3ECB-4C18-BE4E-64CD4CB7D6AC}';

  /// The Windows resources directory used by features such as themes.
  static const String ResourceDir = '{8AD10C31-2ADB-4296-A8F7-E4701232C972}';

  /// Application data that can roam with the current user's profile.
  static const String RoamingAppData = '{3EB685DB-65F9-4CF6-A03A-E3EF65729F3D}';

  /// Shortcuts offered by the current user's Send to menu.
  static const String SendTo = '{8983036C-27C0-404B-8F08-102D10DCFD74}';

  /// The root of the current user's Start menu.
  static const String StartMenu = '{625B53C3-AB48-4EC1-BA1F-A1EF4146FC19}';

  /// Shortcuts launched when the current user signs in.
  static const String Startup = '{B97D20BB-F46A-4C97-BA10-5E3608430854}';

  /// The Windows system directory, normally System32.
  static const String System = '{1AC14E77-02E7-4E5D-B744-2EB1AE5198B7}';

  /// The Windows system directory for 32-bit binaries.
  static const String SystemX86 = '{D65231B0-B2F1-4857-A4CE-A8E7C6EA7D27}';

  /// Document templates in the current user's profile.
  static const String Templates = '{A63293E8-664E-48DB-A079-DF759E0509F7}';

  /// The current user's Videos folder.
  static const String Videos = '{18989B1D-99B5-455B-841C-AB7C74E4DDFC}';

  /// The installation directory of the running Windows system.
  static const String Windows = '{F38BF404-1D43-42F2-9305-67DE0B28FC23}';
}
