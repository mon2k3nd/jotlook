import 'jotlook_persona.dart';

/// Curated poetic daily whisper prompts giving ordinary days a gentle lens
/// of observation — 100% offline, deterministically selected per calendar day
/// and dynamically adapted to each Persona Space.
class DailyWhisperPrompts {
  DailyWhisperPrompts._();

  static const List<(String vi, String en)> prompts = [
    ('Góc ánh sáng đẹp nhất hôm nay', 'The quietest light you saw today'),
    ('Bầu trời lúc bạn bước ra ngoài', 'The sky when you stepped outside'),
    ('Thứ gì đó đang nằm trên bàn lúc này', 'Something resting on your table'),
    ('Một khoảnh khắc khiến bạn mỉm cười', 'Something that made you smile'),
    ('Ly nước hoặc tách cà phê hôm nay', 'What you drank today'),
    ('Màu sắc nổi bật nhất quanh bạn', 'A color that caught your eye'),
    ('Con đường quen thuộc bạn vừa đi qua', 'A familiar path you walked today'),
    ('Một chi tiết nhỏ người khác hay bỏ lỡ', 'A small detail most people miss'),
    ('Bữa ăn làm bạn thấy dễ chịu hôm nay', 'A comforting meal from today'),
    ('Bóng nắng đổ xuống mặt đất', 'Shadows resting on the ground'),
    ('Góc nhỏ bình yên nhất trong ngày', 'Your calmest corner today'),
    ('Khung cửa sổ bạn nhìn qua hôm nay', 'A window you looked through'),
    ('Một vật gắn bó với bạn đã lâu', 'Something you have kept for years'),
    ('Hương vị hay mùi hương của hôm nay', 'The taste or scent of today'),
    ('Chiều muộn khi ngày dần chậm lại', 'Late afternoon slowing down'),
    ('Một mảng xanh giữa phố đông', 'A patch of green in the city'),
    ('Đôi giày và nơi bạn đang đứng', 'Where your feet stood today'),
    ('Ánh đèn khi trời vừa chập tối', 'Lights turning on at dusk'),
    ('Thứ gì đó mềm mại hoặc ấm áp', 'Something soft or warm nearby'),
    ('Một cuốn sách, trang giấy hay dòng chữ', 'Words or pages you read today'),
    ('Khoảnh khắc trước khi ngày khép lại', 'A quiet moment before the day ends'),
    ('Một gương mặt hoặc bóng dáng thân quen', 'Someone familiar in your day'),
    ('Chiếc ly, cái bát hay món đồ mộc mạc', 'An everyday object with charm'),
    ('Mặt nước, cơn mưa hoặc giọt sương', 'Water, rain, or reflections today'),
    ('Thứ bạn vừa hoàn thành hôm nay', 'Something you finished today'),
    ('Một góc nhìn từ trên cao hoặc thật thấp', 'An unusual angle on the ordinary'),
    ('Khoảnh khắc yên tĩnh giữa tiếng ồn', 'Stillness in the middle of noise'),
    ('Sắc trời buổi sáng sớm hôm nay', 'The color of this morning'),
    ('Một thứ màu trắng hoặc đơn sắc', 'Something quiet and monochrome'),
    ('Hơi ấm từ một món đồ uống nóng', 'Warmth in a simple cup'),
    ('Chút lộn xộn đáng yêu của đời thường', 'A charming bit of everyday mess'),
    ('Điều nhỏ bé bạn thấy biết ơn hôm nay', 'One small thing you feel grateful for'),
    ('Nơi bạn dừng chân nghỉ vài phút', 'Where you paused to catch your breath'),
    ('Kết cấu của gỗ, đá hay vải vóc gần bạn', 'A texture worth noticing nearby'),
    ('Khung cảnh đầu tiên khi về đến nhà', 'The first thing you saw coming home'),
    ('Ánh phản chiếu trên kính hay kim loại', 'A reflection in glass or metal'),
  ];

  static const List<(String vi, String en)> soulPrompts = [
    ('Điều nhỏ nhất làm bạn thấy nhẹ lòng hôm nay', 'One small thing that eased your mind today'),
    ('Quay 3 giây góc phòng yên tĩnh nhất lúc này', 'Capture 3s of your calmest corner right now'),
    ('Một âm thanh lúc này bạn muốn nghe lại sau 1 năm', 'A sound right now worth hearing a year later'),
    ('Ánh sáng đẹp nhất ghé qua ngày hôm nay', 'The gentlest light that visited your day'),
    ('Khoảnh khắc bạn dừng lại thở chậm vài giây', 'Where you paused to catch your breath'),
    ('Thứ gì đó đang nằm trên bàn cùng bạn đêm nay', 'Something sitting beside you tonight'),
    ('Một điều bạn thầm biết ơn nhưng chưa nói ra', 'Something you are quietly grateful for'),
    ('Màu bầu trời khi ngày dần chậm lại', 'The sky as your day slows down'),
    ('Gửi 1 clip sáp đỏ cho bản thân 6 tháng sau', 'Seal a short clip for yourself 6 months ahead'),
    ('Một tách đồ uống sưởi ấm tâm trạng hôm nay', 'A drink that warmed your mood today'),
    ('Nơi bạn cảm thấy là chính mình nhất hôm nay', 'Where you felt most yourself today'),
    ('Khung cửa sổ bạn nhìn ra khi cần khoảng lặng', 'A window you looked through for stillness'),
  ];

  static const List<(String vi, String en)> babyPrompts = [
    ('Quay 3 giây nụ cười hoặc ánh mắt của {name} hôm nay', "Catch 3s of {name}'s smile or gaze today"),
    ('Bàn tay hoặc bàn chân nhỏ xíu của {name} lúc này', "{name}'s tiny hands or feet right now"),
    ('Thu lại tiếng bi bô hoặc tiếng cười giòn của {name}', "Record {name}'s babbling or laugh today"),
    ('Món đồ chơi {name} đang mê nhất tuần này', 'The toy {name} loves most this week'),
    ('Khoảnh khắc {name} ngủ yên bình nhất trong ngày', '{name} sleeping peacefully today'),
    ('Một điều mới mẻ {name} vừa tự làm được hôm nay', 'Something new {name} tried today'),
    ('Bữa ăn dễ thương hoặc dính đầy mặt của {name}', "A cute messy meal moment with {name}"),
    ('Khóa 1 clip gửi sinh nhật 18 tuổi của {name}', "Wax-seal a clip for {name}'s 18th birthday"),
    ('Góc nhà bề bộn đầy ắp đồ chơi của {name}', "A cozy corner scattered with {name}'s toys"),
    ('Khoảnh khắc {name} ôm chặt hoặc bám lấy bố mẹ', 'A warm cuddle moment with {name}'),
    ('Biểu cảm ngơ ngác hoặc dỗi hờn đáng yêu của {name}', "An adorable pout or curious look from {name}"),
    ('Đôi giày nhỏ xíu hay bộ đồ hôm nay {name} mặc', "{name}'s little shoes or outfit today"),
  ];

  static const List<(String vi, String en)> petPrompts = [
    ('Quay 3 giây dáng ngủ khó đỡ của {name} hôm nay', "Catch 3s of {name}'s funniest nap pose"),
    ('Ánh mắt đòi ăn đầy quyền lực của {name}', "{name}'s dramatic treat-begging stare"),
    ('Thu tiếng gừ gừ hoặc tiếng mừng khi bạn về nhà', "Record {name}'s purrs or welcome barks"),
    ('Góc cửa sổ hoặc chỗ nằm yêu thích nhất của {name}', "{name}'s favorite sunny spot today"),
    ('Cận cảnh đôi tai, mũi hoặc bàn chân nhỏ của {name}', "Close-up of {name}'s paws, ears, or nose"),
    ('Khoảnh khắc {name} chạy nhảy hoặc chơi đồ chơi', '{name} mid-zoomies or playing today'),
    ('Một góc mới trên cung đường đi dạo cùng {name}', 'A spot along your walk with {name}'),
    ('Biểu cảm ngố tàu nhất trong ngày của {name}', "{name}'s goofiest face today"),
    ('Món ăn vặt làm {name} sáng mắt lên hôm nay', 'The treat that lit up {name} today'),
    ('Khoảnh khắc {name} nằm cuộn tròn bên cạnh bạn', '{name} curled up right beside you'),
    ('Dấu vết "quậy phá" đáng yêu của {name}', "Evidence of {name}'s cute mischief"),
    ('Ánh nắng chiều chiếu lên bộ lông của {name}', "Afternoon sun on {name}'s fur"),
  ];

  static const List<(String vi, String en)> travelPrompts = [
    ('Quay 3 giây nhịp phố và âm thanh đặc trưng ở đây', 'Capture 3s of local street rhythm & sound'),
    ('Món ăn hoặc thức uống địa phương ngon nhất hôm nay', 'The best local bite or drink today'),
    ('Một tấm biển hiệu, góc phố hay kiến trúc lạ mắt', 'A street sign, doorway, or detail here'),
    ('Khung cảnh đầu tiên khi bạn vừa đặt chân tới điểm mới', 'The first view when you arrived here'),
    ('Ánh hoàng hôn hoặc bầu trời trên cung đường hôm nay', 'Sunset or sky along the road today'),
    ('Bàn chân và mặt đường nơi bạn đang đứng', 'Your shoes on the ground you explored'),
    ('Góc quán cà phê dừng chân giữa hành trình', 'A cafe pause in the middle of the trip'),
    ('Con đường nhìn qua cửa kính xe, tàu hay máy bay', 'The road seen through a window today'),
    ('Màu sắc đặc trưng nhất của vùng đất này', 'The signature color of this place'),
    ('Một chi tiết nhỏ nhắc bạn nhớ mãi chuyến đi này', 'One small detail to remember this trip by'),
    ('Ánh đèn phố lên màu khi trời vừa chập tối', 'City or town lights turning on at dusk'),
    ('Khoảnh khắc chậm lại giữa chuyến đi bận rộn', 'A slow breath in a busy travel day'),
  ];

  /// Deterministic prompt for [date], optionally shifted by [shuffleOffset].
  static String forDate(
    DateTime date, {
    required bool isVi,
    int shuffleOffset = 0,
  }) {
    final daySeed = date.year * 372 + date.month * 31 + date.day;
    final idx = ((daySeed + shuffleOffset) % prompts.length + prompts.length) %
        prompts.length;
    final pair = prompts[idx];
    return isVi ? pair.$1 : pair.$2;
  }

  /// Tailored deterministic prompt for a specific [PersonaProfile],
  /// automatically personalizing `{name}` for Baby / Pet spaces!
  static String forPersona(
    DateTime date, {
    required PersonaProfile profile,
    required bool isVi,
    int shuffleOffset = 0,
  }) {
    final pool = switch (profile.persona) {
      JotlookPersona.soul => soulPrompts,
      JotlookPersona.baby => babyPrompts,
      JotlookPersona.pet => petPrompts,
      JotlookPersona.travel => travelPrompts,
    };
    final daySeed = date.year * 372 + date.month * 31 + date.day;
    final idx = ((daySeed + shuffleOffset) % pool.length + pool.length) %
        pool.length;
    final raw = isVi ? pool[idx].$1 : pool[idx].$2;
    final name = profile.effectiveSubjectName(isVi);
    return raw.replaceAll('{name}', name);
  }
}
