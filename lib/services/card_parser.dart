import '../models/business_card.dart';
import 'ocr_service.dart';

class CardParser {
  static final _emailRegex = RegExp(
    r'[a-zA-Z0-9._%+\-]+@[a-zA-Z0-9.\-]+\.[a-zA-Z]{2,}',
  );
  static final _urlRegex = RegExp(
    r'(https?:\/\/)?(www\.)?[a-zA-Z0-9\-]+\.[a-zA-Z]{2,}(\/\S*)?',
    caseSensitive: false,
  );
  static final _phoneRegex = RegExp(
    r'(\+?\d{1,4}[\s\-.]?)?(\(?\d{1,4}\)?[\s\-.]?)?\d{2,4}[\s\-.]?\d{3,4}[\s\-.]?\d{0,4}([\s]*(#|ext|EXT|分機|Máy lẻ)[\s]*\d+)?',
  );

  static const _companyKeywords = [
    '股份有限公司', '有限公司', '責任有限公司', '企業', '集團', '科技', '工業',
    '實業', '工程', '顧問', '工作室', '銀行', '事務所', '壓鑄', '精密', '模具',
    '有限责任公司', '企业', '集团', '实业', '压铸', '电子', '机械', '貿易', '贸易',
    'Co., Ltd', 'Co.,Ltd', 'Corp.', 'Inc.', 'LLC', 'Ltd.', 'Group', 'JSC',
    'Công ty', 'CÔNG TY', 'TNHH', 'Cổ phần', 'CỔ PHẦN', 'Tập đoàn', 'Nhà máy',
    'Xí nghiệp', 'Chi nhánh',
  ];

  static const _titleKeywords = [
    '董事長', '總經理', '副總', '協理', '處長', '部長', '經理', '副理',
    '課長', '主任', '組長', '工程師', '專員', '業務', '代表', '執行長',
    '技術長', '營運長', '廠長', '總監',
    '董事长', '总经理', '副总', '协理', '处长', '经理', '课长', '工程师',
    '专员', '业务', '厂长', '总监', '采购', '採購', '副总裁', '总裁', '總裁',
    'CEO', 'CTO', 'CFO', 'COO', 'VP', 'Director', 'Manager', 'Engineer',
    'Lead', 'Specialist', 'Consultant', 'Sales', 'Supervisor', 'President',
    'Giám đốc', 'Phó giám đốc', 'Trưởng phòng', 'Phó phòng', 'Kỹ sư',
    'Nhân viên', 'Kinh doanh', 'Mua hàng', 'Quản lý', 'Chủ tịch', 'Tổ trưởng',
  ];

  static const _addressKeywords = [
    '台北市', '臺北市', '新北市', '桃園市', '台中市', '臺中市', '台南市',
    '臺南市', '高雄市', '新竹', '深圳市', '广州市', '东莞市', '苏州市', '上海市',
    '縣', '區', '路', '街', '街道', '社区', '社區', '大厦', '大廈', '大道',
    '工业园', '工業園', '开发区', '開發區', '段', '巷', '弄', '號', '樓',
    '工业区', '工業區', '省', '市', '区', '号', '楼',
    'Rd.', 'St.', 'Ave.', 'Dist.', 'Floor', 'Taiwan', 'Vietnam', 'China',
    'Đ/c', 'Địa chỉ', 'KCN', 'Khu công nghiệp', 'Tỉnh', 'Thành phố',
    'Huyện', 'Xã', 'Phường', 'Quận', 'Đường', 'Việt Nam', 'Vĩnh Phúc',
    'Bắc Ninh', 'Hà Nội', 'TP.HCM', 'Bình Dương', 'Đồng Nai',
  ];

  static const _noiseKeywords = [
    '股票代码', '股票代碼', '统编', '統編', '統一編號', '统一社会信用代码',
    'Stock Code', 'QR Code', '掃碼', '扫码',
  ];

  static const _vietnameseSurnames = [
    'nguyễn', 'nguyen', 'trần', 'tran', 'lê', 'le', 'phạm', 'pham',
    'hoàng', 'hoang', 'huỳnh', 'huynh', 'phan', 'vũ', 'vu', 'võ', 'vo',
    'đặng', 'dang', 'bùi', 'bui', 'đỗ', 'do', 'hồ', 'ho', 'ngô', 'ngo',
    'dương', 'duong', 'lý', 'ly', 'đoàn', 'doan', 'trương', 'truong',
  ];

  static const _cjkCommonSurnames =
      '趙錢孫李周吳鄭王馮陳褚衛蔣沈韓楊朱秦尤許何呂施張孔曹嚴華金魏陶姜戚謝鄒喻柏水竇章雲蘇潘葛奚範彭郎魯韋昌馬苗鳳花方俞任袁柳酆鮑史唐費廉岑薛雷賀倪湯滕殷羅畢郝鄔安常樂于時傅皮卞齊康伍余元卜顧孟平黃和穆蕭尹姚邵湛汪祁毛禹狄米貝明臧計伏成戴談宋茅龐熊紀舒屈項祝董梁杜阮藍閔席季麻強賈路婁危江童顏郭梅盛林刁鍾徐邱駱高夏蔡田樊胡凌霍虞萬支柯昝管盧莫經房裘繆干解應宗丁宣賁鄧郁單杭洪包諸左石崔吉鈕龔程嵇邢滑裴陸榮翁荀羊於惠甄麴家封芮羿儲靳汲邴糜松井段富巫烏焦巴弓牧隗山谷車侯宓蓬全郗班仰秋仲伊宮寧仇欒暴甘鈄厲戎祖武符劉景詹束龍葉幸司韶郜黎薊薄印宿白懷蒲邰從鄂索咸籍賴卓藺屠蒙池喬陰鬱胥能蒼雙聞莘黨翟譚貢勞逄姬申扶堵冉宰酈雍郤璩桑桂濮牛壽通邊扈燕冀郟浦尚農溫別莊晏柴瞿閻充慕連茹習宦艾魚容向古易慎戈廖庾終暨居衡步都耿滿弘匡國文寇廣祿闕東歐殳沃利蔚越夔隆師鞏厙聶晁勾敖融冷訾辛闞那簡饒空曾毋沙乜養鞠須豐巢關蒯相查後荊紅游竺權逯蓋益桓公'
      '赵钱孙李周吴郑王冯陈褚卫蒋沈韩杨朱秦尤许何吕施张孔曹严华金魏陶姜戚谢邹喻柏水窦章云苏潘葛奚范彭郎鲁韦昌马苗凤花方俞任袁柳酆鲍史唐费廉岑薛雷贺倪汤滕殷罗毕郝邬安常乐于时傅皮卞齐康伍余元卜顾孟平黄和穆萧尹姚邵湛汪祁毛禹狄米贝明臧计伏成戴谈宋茅庞熊纪舒屈项祝董梁杜阮蓝闵席季麻强贾路娄危江童颜郭梅盛林刁钟徐邱骆高夏蔡田樊胡凌霍虞万支柯昝管卢莫经房裘缪干解应宗丁宣贲邓郁单杭洪包诸左石崔吉钮龚程嵇邢滑裴陆荣翁荀羊于惠甄曲家封芮羿储靳汲邴糜松井段富巫乌焦巴弓牧隗山谷车侯宓蓬全郗班仰秋仲伊宫宁仇栾暴甘钭厉戎祖武符刘景詹束龙叶幸司韶郜黎蓟薄印宿白怀蒲邰从鄂索咸籍赖卓蔺屠蒙池乔阴郁胥能苍双闻莘党翟谭贡劳逢姬申扶堵冉宰郦雍却璩桑桂濮牛寿通边扈燕冀郏浦尚农温别庄晏柴瞿阎充慕连茹习宦艾鱼容向古易慎戈廖庾终暨居衡步都耿满弘匡国文寇广禄阙东欧殳沃利蔚越夔隆师巩厍聂晁勾敖融冷訾辛阚那简饶空曾毋沙乜养鞠须丰巢关蒯相查后荆红游竺权逯盖益桓公';

  static BusinessCard parse({
    required String rawText,
    required List<OcrLineItem> lines,
    required String imagePath,
    String backImagePath = '',
  }) {
    String email = '', website = '', mobile = '', phone = '', fax = '';
    String company = '', title = '', address = '', name = '';
    final remaining = <OcrLineItem>[];
    final titleTops = <double>[];

    for (final item in lines) {
      final text = item.text;
      final lower = text.toLowerCase();
      var consumed = false;

      if (_noiseKeywords.any((kw) => lower.contains(kw.toLowerCase()))) {
        continue;
      }

      final emailMatch = _emailRegex.firstMatch(text);
      if (emailMatch != null && email.isEmpty) {
        email = emailMatch.group(0)!;
        consumed = true;
      }

      if (!consumed &&
          (lower.contains('http') || lower.contains('www.')) &&
          website.isEmpty) {
        final urlMatch = _urlRegex.firstMatch(text);
        if (urlMatch != null) {
          website = urlMatch.group(0)!;
          consumed = true;
        }
      }

      final digitsOnly = text.replaceAll(RegExp(r'[^0-9]'), '');
      if (!consumed && digitsOnly.length >= 7) {
        final phoneMatch = _phoneRegex.firstMatch(text);
        if (phoneMatch != null) {
          final number = phoneMatch.group(0)!.trim();
          if (_isFaxLine(lower)) {
            if (fax.isEmpty) fax = number;
            consumed = true;
          } else if (_isMobileLine(lower, digitsOnly)) {
            if (mobile.isEmpty) mobile = number;
            consumed = true;
          } else {
            if (phone.isEmpty) {
              phone = number;
            } else if (mobile.isEmpty) {
              mobile = number;
            }
            consumed = true;
          }
        }
      }

      if (consumed) continue;

      if (_companyKeywords.any((kw) => lower.contains(kw.toLowerCase()))) {
        company = company.isEmpty ? text : '$company $text';
        continue;
      }
      if (_addressKeywords.any((kw) => lower.contains(kw.toLowerCase())) &&
          text.length >= 6) {
        address = address.isEmpty ? text : '$address $text';
        continue;
      }
      if (_titleKeywords.any((kw) => lower.contains(kw.toLowerCase()))) {
        title = title.isEmpty ? text : '$title / $text';
        titleTops.add(item.top);
        continue;
      }
      remaining.add(item);
    }

    if (remaining.isNotEmpty) {
      final candidates = remaining.where((e) {
        final stripped = e.text.replaceAll(RegExp(r'\s+'), '');
        if (stripped.length < 2 || stripped.length > 28) return false;
        if (RegExp(r'^\d+$').hasMatch(stripped)) return false;

        // 模糊排除公司品牌簡稱（若候選字有連續 2 個以上字元出現在公司名稱中，即為品牌 Logo 文字）
        final cleanBrand =
            stripped.replaceAll(RegExp(r'^[A-Za-z0-9]+'), '');
        if (company.isNotEmpty && _overlapsCompany(cleanBrand, company)) {
          return false;
        }
        return true;
      }).toList();

      if (candidates.isNotEmpty) {
        candidates.sort((a, b) {
          return _scoreNameCandidate(b, titleTops, company)
              .compareTo(_scoreNameCandidate(a, titleTops, company));
        });
        name = candidates.first.text;
      }
    }

    final country = _inferCountry(address, mobile, phone, rawText);

    return BusinessCard(
      name: name,
      title: title,
      company: company,
      mobile: mobile,
      phone: phone,
      fax: fax,
      email: email,
      website: website,
      address: address,
      country: country,
      imagePath: imagePath,
      backImagePath: backImagePath,
      rawText: rawText,
    );
  }

  static bool _overlapsCompany(String candidate, String company) {
    if (candidate.length < 2) return false;
    if (company.contains(candidate)) return true;
    final compNoSpace = company.replaceAll(RegExp(r'\s+'), '');
    for (int i = 0; i <= candidate.length - 2; i++) {
      final sub = candidate.substring(i, i + 2);
      if (compNoSpace.contains(sub)) return true;
    }
    return false;
  }

  static double _scoreNameCandidate(
    OcrLineItem item,
    List<double> titleTops,
    String company,
  ) {
    double score = item.height * 0.4;
    final trimmed = item.text.trim();
    final noSpace = trimmed.replaceAll(' ', '');

    if (RegExp(r'^[\u4e00-\u9fff]{2,4}$').hasMatch(noSpace)) {
      if (noSpace.length <= 3) score += 25;
      if (_cjkCommonSurnames.contains(noSpace[0])) {
        score += 45;
      } else if (noSpace.length >= 4) {
        // 非姓氏開頭之 4 字中文詞多為品牌簡稱，大幅扣分
        score -= 50;
      }
    }

    // 含英文前綴如 "B 银宝山新" 多為 Logo，扣分
    if (RegExp(r'^[A-Za-z]\s+[\u4e00-\u9fff]+').hasMatch(trimmed)) {
      score -= 60;
    }

    final firstWord = trimmed.split(RegExp(r'\s+')).first.toLowerCase();
    if (_vietnameseSurnames.contains(firstWord)) {
      score += 40;
    }

    // 緊鄰職稱正上方 (+45)
    for (final tTop in titleTops) {
      final dy = tTop - item.top;
      if (dy > 0 && dy < item.height * 3.5) {
        score += 45;
        break;
      }
    }
    return score;
  }

  static String _inferCountry(
    String address,
    String mobile,
    String phone,
    String rawText,
  ) {
    final all = '$address $mobile $phone $rawText'.toLowerCase();
    if (all.contains('台灣') ||
        all.contains('臺灣') ||
        all.contains('taiwan') ||
        all.contains('+886') ||
        mobile.startsWith('09')) {
      return '台灣 (TW)';
    }
    if (all.contains('việt nam') ||
        all.contains('vietnam') ||
        all.contains('+84') ||
        all.contains('vĩnh phúc') ||
        all.contains('bắc ninh') ||
        all.contains('hà nội')) {
      return '越南 (VN)';
    }
    if (all.contains('深圳') ||
        all.contains('苏州') ||
        all.contains('蘇州') ||
        all.contains('广州') ||
        all.contains('上海') ||
        all.contains('china') ||
        all.contains('+86')) {
      return '中國 (CN)';
    }
    return '';
  }

  static BusinessCard mergeFrontAndBack(
    BusinessCard front,
    BusinessCard back,
  ) {
    return front.copyWith(
      name: front.name.isNotEmpty ? front.name : back.name,
      title: front.title.isNotEmpty ? front.title : back.title,
      company: front.company.isNotEmpty ? front.company : back.company,
      mobile: front.mobile.isNotEmpty ? front.mobile : back.mobile,
      phone: front.phone.isNotEmpty ? front.phone : back.phone,
      fax: front.fax.isNotEmpty ? front.fax : back.fax,
      email: front.email.isNotEmpty ? front.email : back.email,
      website: front.website.isNotEmpty ? front.website : back.website,
      address: front.address.isNotEmpty ? front.address : back.address,
      country: front.country.isNotEmpty ? front.country : back.country,
      backImagePath: back.imagePath,
      rawText: '${front.rawText}\n--- 背面 ---\n${back.rawText}',
    );
  }

  static bool _isFaxLine(String lower) =>
      lower.contains('fax') ||
      lower.contains('傳真') ||
      lower.contains('传真') ||
      RegExp(r'^f[:.\s]').hasMatch(lower);

  static bool _isMobileLine(String lower, String digitsOnly) {
    if (lower.contains('mobile') ||
        lower.contains('cell') ||
        lower.contains('手機') ||
        lower.contains('手机') ||
        lower.contains('行動') ||
        lower.contains('di động') ||
        lower.contains('dđ') ||
        RegExp(r'^m[:.\s]').hasMatch(lower)) {
      return true;
    }
    if (digitsOnly.length == 11 && digitsOnly.startsWith('1')) return true;
    if (digitsOnly.startsWith('861') && digitsOnly.length == 13) return true;
    return digitsOnly.startsWith('09') ||
        digitsOnly.startsWith('8869') ||
        digitsOnly.startsWith('849') ||
        digitsOnly.startsWith('843') ||
        digitsOnly.startsWith('848') ||
        digitsOnly.startsWith('847');
  }
}
