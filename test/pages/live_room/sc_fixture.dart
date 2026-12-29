import 'package:PiliPlus/models_new/live/live_superchat/item.dart';
import 'package:PiliPlus/models_new/live/live_superchat/user_info.dart';

SuperChatItem scFixture(int id, {String face = ''}) => SuperChatItem(
  id: id,
  uid: 1,
  price: 30,
  backgroundColor: '#EDF5FF',
  backgroundBottomColor: '#2A60B2',
  backgroundPriceColor: '#7497CD',
  messageFontColor: '#FFFFFF',
  startSime: 1700000000,
  endTime: DateTime.now().millisecondsSinceEpoch ~/ 1000 + 300,
  message: '本地留言 $id',
  token: '',
  ts: 1700000000,
  userInfo: UserInfo(
    face: face,
    faceFrame: null,
    uname: '观众',
    nameColor: '#666666',
  ),
  roomid: 1,
);
