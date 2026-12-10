import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:intl/intl.dart';
import 'package:qinglong_app/base/single_account_page.dart';

import '../main.dart';

class Utils {
  static void hideKeyBoard(BuildContext context) {
    FocusScope.of(context).requestFocus(FocusNode());
  }

  static String formatGMTTime(String gmtTime) {
    // "Wed Jan 12 2022 20:33:39 GMT+0800 (中国标准时间)"
    try {
      if (gmtTime.isEmpty) return "-";
      List<String> splitedStr = gmtTime.split(" ");

      int year = int.parse(splitedStr[3]);
      String time = splitedStr[4];
      List<String> splitedTime = time.split(":");
      int hour = int.parse(splitedTime[0]);
      int min = int.parse(splitedTime[1]);
      int second = int.parse(splitedTime[2]);

      int day = int.parse(splitedStr[2]);

      String month = "01";

      switch (splitedStr[1]) {
        case "Jan":
          month = "01";
          break;
        case "Feb":
          month = "02";
          break;
        case "Mar":
          month = "03";
          break;
        case "Apr":
          month = "04";
          break;
        case "May":
          month = "05";
          break;
        case "Jun":
          month = "06";
          break;
        case "Jul":
          month = "07";
          break;
        case "Aug":
          month = "08";
          break;
        case "Sep":
          month = "09";
          break;
        case "Oct":
          month = "10";
          break;
        case "Nov":
          month = "11";
          break;
        case "Dec":
          month = "12";
          break;
      }

      var date = DateTime(year, int.parse(month), day, hour, min, second);

      return formatMessageTime(date.millisecondsSinceEpoch);
    } catch (e) {
      return "-";
    }
  }

  static String formatTime2(String? time) {
    try {
      if (time == null || time.isEmpty) {
        return "--";
      }
      return formatMessageTime(DateTime.parse(time).millisecondsSinceEpoch);
    } catch (e) {
      logger.e(e);
    }
    return '--';
  }

  static String formatMessageTime(int time) {
    if (time == 0) {
      return "-";
    }
    DateTime current = DateTime.now();
    DateTime chatTime;
    if (time.toString().length == 10) {
      chatTime = DateTime.fromMillisecondsSinceEpoch(time * 1000);
    } else {
      chatTime = DateTime.fromMillisecondsSinceEpoch(time);
    }

    if (current.year == chatTime.year) {
      if (chatTime.month != current.month) {
        return DateFormat("M/d H:mm").format(chatTime);
      } else {
        if (current.day == chatTime.day) {
          if (chatTime.hour <= 12) {
            return DateFormat("上午 H:mm").format(chatTime);
          } else {
            return DateFormat("下午 H:mm").format(chatTime);
          }
        } else if (chatTime.day == current.day - 1) {
          return DateFormat("昨天 H:mm").format(chatTime);
        } else {
          return DateFormat("M/d H:mm").format(chatTime);
        }
      }
    } else {
      return DateFormat("yyyy/M/d HH:mm").format(chatTime);
    }
  }

  /// 相对时间：刚刚 / N 分钟前 / N 小时后 / N 天前；超过一周退回具体时间。
  /// 兼容 10 位秒与 13 位毫秒时间戳，0 或异常值返回 "-"。
  static String formatRelativeTime(int time) {
    if (time <= 0) return "-";
    DateTime target;
    try {
      target = time.toString().length == 10
          ? DateTime.fromMillisecondsSinceEpoch(time * 1000)
          : DateTime.fromMillisecondsSinceEpoch(time);
    } catch (e) {
      return "-";
    }

    final int diffSeconds = target.difference(DateTime.now()).inSeconds;
    if (diffSeconds >= 0) {
      // 未来时间
      if (diffSeconds < 60) return "即将";
      if (diffSeconds < 60 * 60) return "${diffSeconds ~/ 60} 分钟后";
      if (diffSeconds < 24 * 60 * 60) return "${diffSeconds ~/ 3600} 小时后";
    } else {
      // 过去时间
      final int pastSeconds = -diffSeconds;
      if (pastSeconds < 60) return "刚刚";
      if (pastSeconds < 60 * 60) return "${pastSeconds ~/ 60} 分钟前";
      if (pastSeconds < 24 * 60 * 60) return "${pastSeconds ~/ 3600} 小时前";
      if (pastSeconds < 7 * 24 * 60 * 60) return "${pastSeconds ~/ 86400} 天前";
    }
    return formatMessageTime(target.millisecondsSinceEpoch);
  }
}

String getProviderName(BuildContext context) {
  return SingleAccountPageState.ofUserInfo(context).host ?? "";
}
