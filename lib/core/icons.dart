import 'package:flutter/widgets.dart';

/// مسارات صور الأيقونات المستخدمة في الأزرار والقوائم.
class Ic {
  static const _dir = 'assets/icons';

  static const search = '$_dir/ic_search.webp';
  static const crown = '$_dir/ic_crown.webp';
  static const bars = '$_dir/ic_bars.webp';
  static const home = '$_dir/ic_home.webp';
  static const game = '$_dir/ic_game.webp';
  static const chat = '$_dir/ic_chat.webp';
  static const user = '$_dir/ic_user.webp';
  static const power = '$_dir/ic_power.webp';
  static const clock = '$_dir/ic_clock.webp';
  static const mic = '$_dir/ic_mic.webp';
  static const micOff = '$_dir/ic_mic_off.webp';
  static const gift = '$_dir/ic_gift.webp';
  static const grid = '$_dir/ic_grid.webp';
  static const settings = '$_dir/ic_settings.webp';
  static const headset = '$_dir/ic_headset.webp';
  static const edit = '$_dir/ic_edit.webp';
  static const star = '$_dir/ic_star.webp';
  static const shirt = '$_dir/ic_shirt.webp';
  static const bag = '$_dir/ic_bag.webp';
  static const mail = '$_dir/ic_mail.webp';
  static const list = '$_dir/ic_list.webp';
  static const trophy = '$_dir/ic_trophy.webp';
  static const chevron = '$_dir/ic_chevron.webp';
  // هدايا المتجر
  static const rose = '$_dir/ic_rose.webp';
  static const heart = '$_dir/ic_heart.webp';
  static const coffee = '$_dir/ic_coffee.webp';
  static const rocket = '$_dir/ic_rocket.webp';
  static const car = '$_dir/ic_car.webp';
  static const palace = '$_dir/ic_palace.webp';
  // أيقونات القوائم والأزرار الإضافية
  static const store = '$_dir/ic_store.webp';
  static const moments = '$_dir/ic_moments.webp';
  static const tasks = '$_dir/ic_tasks.webp';
  static const family = '$_dir/ic_family.webp';
  static const insights = '$_dir/ic_insights.webp';
  static const events = '$_dir/ic_events.webp';
  static const link = '$_dir/ic_link.webp';
  static const shield = '$_dir/ic_shield.webp';
  static const flag = '$_dir/ic_flag.webp';
  static const campaign = '$_dir/ic_campaign.webp';
  static const bell = '$_dir/ic_bell.webp';
  static const tune = '$_dir/ic_tune.webp';
  static const more = '$_dir/ic_more.webp';
  static const emoji = '$_dir/ic_emoji.webp';
  static const music = '$_dir/ic_music.webp';
  static const volumeOn = '$_dir/ic_volume_on.webp';
  static const volumeOff = '$_dir/ic_volume_off.webp';
  static const palette = '$_dir/ic_palette.webp';
  static const lock = '$_dir/ic_lock.webp';
  static const unlock = '$_dir/ic_unlock.webp';
  static const bolt = '$_dir/ic_bolt.webp';
  static const leave = '$_dir/ic_leave.webp';
  static const eye = '$_dir/ic_eye.webp';
  static const eyeOff = '$_dir/ic_eye_off.webp';
  static const seat = '$_dir/ic_seat.webp';
  static const trash = '$_dir/ic_trash.webp';

  static String forGift(String id) {
    switch (id) {
      case 'rose':
        return rose;
      case 'heart':
        return heart;
      case 'coffee':
        return coffee;
      case 'star':
        return star;
      case 'crown':
        return crown;
      case 'rocket':
        return rocket;
      case 'car':
        return car;
      case 'palace':
        return palace;
      default:
        return gift;
    }
  }
}

/// يعرض صورة الأيقونة بالحجم واللون المحددين.
class Icn extends StatelessWidget {
  final String paths;
  final double size;
  final Color color;
  final double sw;
  const Icn(this.paths, {super.key, this.size = 23, required this.color, this.sw = 1.6});

  @override
  Widget build(BuildContext context) {
    return Image.asset(
      paths,
      width: size,
      height: size,
      color: color,
      colorBlendMode: BlendMode.srcIn,
      filterQuality: FilterQuality.medium,
      excludeFromSemantics: true,
    );
  }
}

/// عملة الذهب (صورة).
class CoinIcon extends StatelessWidget {
  final double size;
  const CoinIcon(this.size, {super.key});
  @override
  Widget build(BuildContext context) => Image.asset(
        'assets/icons/ic_coin.webp',
        width: size,
        height: size,
        filterQuality: FilterQuality.medium,
        excludeFromSemantics: true,
      );
}

/// أيقونة الماسة (صورة).
class DiamondIcon extends StatelessWidget {
  final double size;
  final Color color;
  final double opacity;
  const DiamondIcon(this.size, {super.key, required this.color, this.opacity = 1});
  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: opacity.clamp(0.0, 1.0),
      child: Image.asset(
        'assets/icons/ic_diamond.webp',
        width: size,
        height: size,
        filterQuality: FilterQuality.medium,
        excludeFromSemantics: true,
      ),
    );
  }
}
