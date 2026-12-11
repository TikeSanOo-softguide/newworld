String? validateSettingsOldPassword(String value) {
  if (value.trim().isEmpty) return '旧密码不可为空！';
  return null;
}

String? validateSettingsNewPassword(String value) {
  if (value.length < 8 || value.length > 30) {
    return '密码长度必须为8-30个字符！';
  }
  if (!RegExp(r'^[A-Za-z0-9]+$').hasMatch(value) ||
      !RegExp(r'[A-Za-z]').hasMatch(value) ||
      !RegExp(r'[0-9]').hasMatch(value)) {
    return '密码必须包含字母和数字，且只能使用ASCII字母和数字！';
  }
  return null;
}

String? validateSettingsPasswordsDiffer(
  String oldPassword,
  String newPassword,
) {
  if (oldPassword.trim() == newPassword) {
    return '新密码不能与当前密码相同！';
  }
  return null;
}

String? validateSettingsPasswordConfirmation(
  String confirmation,
  String newPassword,
) {
  if (confirmation.isEmpty) return '确认新密码不可为空！';
  if (confirmation != newPassword) return '两次密码不同！';
  return null;
}
