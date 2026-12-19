import 'dart:async';
import 'dart:ui';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'cloudflare_api.dart';
import 'package:geolocator/geolocator.dart';
import 'package:flutter_background_service/flutter_background_service.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

final db=PeykApi();
const storeLatValue=String.fromEnvironment('STORE_LAT',defaultValue:'0');
final storeLat=double.tryParse(storeLatValue)??0;
const storeLngValue=String.fromEnvironment('STORE_LNG',defaultValue:'0');
final storeLng=double.tryParse(storeLngValue)??0;
Future<void> main() async { WidgetsFlutterBinding.ensureInitialized();const init=InitializationSettings(android:AndroidInitializationSettings('@mipmap/ic_launcher'));await FlutterLocalNotificationsPlugin().initialize(init);await FlutterLocalNotificationsPlugin().resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()?.requestNotificationsPermission();await db.auth.restore();runApp(const App()); }
class App extends StatelessWidget { const App({super.key}); @override Widget build(BuildContext c)=>MaterialApp(title:'محمد ششم، پیک',debugShowCheckedModeBanner:false,theme:ThemeData(colorScheme:ColorScheme.fromSeed(seedColor:const Color(0xffc91f32),brightness:Brightness.light),useMaterial3:true,scaffoldBackgroundColor:const Color(0xfff7f7f7),appBarTheme:const AppBarTheme(backgroundColor:Color(0xff151515),foregroundColor:Colors.white,elevation:0,centerTitle:false),cardTheme:CardThemeData(color:Colors.white,elevation:0,margin:const EdgeInsets.only(bottom:12),shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(18),side:const BorderSide(color:Color(0xffe4ebef)))),inputDecorationTheme:InputDecorationTheme(filled:true,fillColor:const Color(0xfff8fbfb),border:OutlineInputBorder(borderRadius:BorderRadius.circular(12),borderSide:const BorderSide(color:Color(0xffdce5e8))),enabledBorder:OutlineInputBorder(borderRadius:BorderRadius.circular(12),borderSide:const BorderSide(color:Color(0xffdce5e8)))),filledButtonTheme:FilledButtonThemeData(style:FilledButton.styleFrom(backgroundColor:const Color(0xffc91f32),foregroundColor:Colors.white,padding:const EdgeInsets.symmetric(horizontal:18,vertical:14),shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(12))))),builder:(context,child)=>Directionality(textDirection:TextDirection.rtl,child:child??const SizedBox.shrink()),home:const Gate()); }
class Gate extends StatelessWidget { const Gate({super.key}); @override Widget build(BuildContext c)=>ValueListenableBuilder<bool>(valueListenable:PeykAuth.signedIn,builder:(c,signedIn,_)=>signedIn?const Home():const Login()); }
String normalizeIranianPhone(String raw) {
  var value=raw
      .replaceAllMapped(RegExp(r'[۰-۹]'), (match) => String.fromCharCode(match[0]!.codeUnitAt(0)-1776))
      .replaceAllMapped(RegExp(r'[٠-٩]'), (match) => String.fromCharCode(match[0]!.codeUnitAt(0)-1632))
      .replaceAll(RegExp(r'[\s\-()]'), '');
  if(value.startsWith('0098')) value='+98'+value.substring(4);
  else if(value.startsWith('098')) value='+98'+value.substring(3);
  else if(value.startsWith('98')) value='+'+value;
  else if(value.startsWith('0')) value='+98'+value.substring(1);
  else if(!value.startsWith('+')) value='+'+value;
  return value;
}
class Login extends StatefulWidget {
  const Login({super.key});
  @override State<Login> createState()=>_LoginState();
}
class _LoginState extends State<Login> {
  final phone=TextEditingController(), password=TextEditingController();
  final formKey=GlobalKey<FormState>();
  bool busy=false, obscure=true;
  String err='';
  @override void dispose(){phone.dispose();password.dispose();super.dispose();}
  Future<void> go() async {
    if(!(formKey.currentState?.validate()??false))return;
    FocusScope.of(context).unfocus();
    setState(() { busy=true; err=''; });
    try {
      final number=normalizeIranianPhone(phone.text.trim());
      await db.auth.signInWithPassword(phone:number,password:password.text);
    } catch(x) {
      if(mounted)setState(()=>err=x.toString().replaceFirst('Exception: ',''));
    } finally {
      if(mounted)setState(()=>busy=false);
    }
  }
  @override Widget build(BuildContext context) {
    return Scaffold(
      body: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topRight,end: Alignment.bottomLeft,
            colors:[Color(0xfff0f3f5),Color(0xfffafafa),Color(0xfff4eeee)],
          ),
        ),
        child: SafeArea(
          child: LayoutBuilder(builder:(context,constraints)=>SingleChildScrollView(
            padding:const EdgeInsets.symmetric(horizontal:20,vertical:32),
            child: ConstrainedBox(
              constraints:BoxConstraints(minHeight:constraints.maxHeight-64),
              child: Center(
                child: ConstrainedBox(
                  constraints:const BoxConstraints(maxWidth:440),
                  child: Card(
                    clipBehavior:Clip.antiAlias,
                    elevation:10,
                    shadowColor:const Color(0x180d1b2a),
                    shape:RoundedRectangleBorder(
                      borderRadius:BorderRadius.circular(26),
                      side:const BorderSide(color:Color(0xffe6e9eb)),
                    ),
                    child:Padding(
                      padding:const EdgeInsets.fromLTRB(26,30,26,24),
                      child:Form(
                        key:formKey,
                        child:Column(
                          mainAxisSize:MainAxisSize.min,
                          crossAxisAlignment:CrossAxisAlignment.stretch,
                          children:[
                            Center(
                              child:Container(
                                width:86,height:86,
                                padding:const EdgeInsets.all(7),
                                decoration:BoxDecoration(
                                  color:const Color(0xff132b3a),
                                  borderRadius:BorderRadius.circular(24),
                                  boxShadow:const [BoxShadow(color:Color(0x22078b83),blurRadius:20,offset:Offset(0,8))],
                                ),
                                child:SvgPicture.asset('assets/fleet-mark.svg',fit:BoxFit.contain),
                              ),
                            ),
                            const SizedBox(height:20),
                            const Text('محمد ششم، پیک',textAlign:TextAlign.center,
                              style:TextStyle(fontSize:25,fontWeight:FontWeight.w800,color:Color(0xff17232d))),
                            const SizedBox(height:7),
                            const Text('ورود به حساب کاربری پیک',textAlign:TextAlign.center,
                              style:TextStyle(fontSize:14,color:Color(0xff697780))),
                            const SizedBox(height:28),
                            const Text('شماره موبایل',style:TextStyle(fontSize:13,fontWeight:FontWeight.w700)),
                            const SizedBox(height:8),
                            TextFormField(
                              controller:phone,
                              keyboardType:TextInputType.phone,
                              textDirection:TextDirection.ltr,
                              textAlign:TextAlign.left,
                              textInputAction:TextInputAction.next,
                              autofillHints:const [AutofillHints.username,AutofillHints.telephoneNumber],
                              decoration:InputDecoration(
                                hintText:'0912 345 6789',
                                prefixIcon:const Icon(Icons.phone_android_rounded),
                                filled:true,fillColor:const Color(0xfff7f9fa),
                                contentPadding:const EdgeInsets.symmetric(horizontal:15,vertical:16),
                                border:OutlineInputBorder(borderRadius:BorderRadius.circular(13),borderSide:const BorderSide(color:Color(0xffdce3e7))),
                                enabledBorder:OutlineInputBorder(borderRadius:BorderRadius.circular(13),borderSide:const BorderSide(color:Color(0xffdce3e7))),
                              ),
                              validator:(value){
                                final normalized=normalizeIranianPhone(value??'');
                                return RegExp(r'^\+989\d{9}$').hasMatch(normalized)?null:'شماره موبایل معتبر وارد کنید.';
                              },
                            ),
                            const SizedBox(height:18),
                            const Text('رمز عبور',style:TextStyle(fontSize:13,fontWeight:FontWeight.w700)),
                            const SizedBox(height:8),
                            TextFormField(
                              controller:password,
                              obscureText:obscure,
                              textDirection:TextDirection.ltr,
                              textInputAction:TextInputAction.done,
                              autofillHints:const [AutofillHints.password],
                              onFieldSubmitted:(_){if(!busy)go();},
                              decoration:InputDecoration(
                                hintText:'رمز عبور خود را وارد کنید',
                                prefixIcon:const Icon(Icons.lock_outline_rounded),
                                suffixIcon:IconButton(
                                  tooltip:obscure?'نمایش رمز عبور':'پنهان‌کردن رمز عبور',
                                  onPressed:()=>setState(()=>obscure=!obscure),
                                  icon:Icon(obscure?Icons.visibility_outlined:Icons.visibility_off_outlined),
                                ),
                                filled:true,fillColor:const Color(0xfff7f9fa),
                                contentPadding:const EdgeInsets.symmetric(horizontal:15,vertical:16),
                                border:OutlineInputBorder(borderRadius:BorderRadius.circular(13),borderSide:const BorderSide(color:Color(0xffdce3e7))),
                                enabledBorder:OutlineInputBorder(borderRadius:BorderRadius.circular(13),borderSide:const BorderSide(color:Color(0xffdce3e7))),
                              ),
                              validator:(value)=>(value==null||value.isEmpty)?'رمز عبور را وارد کنید.':null,
                            ),
                            if(err.isNotEmpty)...[
                              const SizedBox(height:14),
                              Container(
                                padding:const EdgeInsets.all(12),
                                decoration:BoxDecoration(color:const Color(0xffffeeee),borderRadius:BorderRadius.circular(11),border:Border.all(color:const Color(0xffffd4d4))),
                                child:Row(children:[
                                  const Icon(Icons.error_outline,color:Color(0xffb42332),size:19),
                                  const SizedBox(width:8),
                                  Expanded(child:Text(err,style:const TextStyle(color:Color(0xffa51e2d),fontSize:12))),
                                ]),
                              ),
                            ],
                            const SizedBox(height:22),
                            SizedBox(
                              height:52,
                              child:FilledButton(
                                onPressed:busy?null:go,
                                child:busy
                                  ?const SizedBox(width:21,height:21,child:CircularProgressIndicator(strokeWidth:2.2,color:Colors.white))
                                  :const Row(mainAxisAlignment:MainAxisAlignment.center,children:[
                                      Text('ورود به سامانه',style:TextStyle(fontSize:15,fontWeight:FontWeight.w700)),
                                      SizedBox(width:9),Icon(Icons.arrow_back_rounded,size:19),
                                    ]),
                              ),
                            ),
                            const SizedBox(height:18),
                            Container(
                              padding:const EdgeInsets.all(12),
                              decoration:BoxDecoration(color:const Color(0xfff2f5f6),borderRadius:BorderRadius.circular(12)),
                              child:const Row(crossAxisAlignment:CrossAxisAlignment.start,children:[
                                Icon(Icons.info_outline_rounded,size:18,color:Color(0xff526773)),
                                SizedBox(width:8),
                                Expanded(child:Text('برای دریافت شناسه ورود و رمز اولیه، با مسئول شعبه خود هماهنگ کنید.',style:TextStyle(fontSize:11,height:1.8,color:Color(0xff52616a)))),
                              ]),
                            ),
                            const SizedBox(height:18),
                            const Text('PEYK  ·  MOHAMMAD SHISHAM',textAlign:TextAlign.center,
                              style:TextStyle(fontSize:9,letterSpacing:1.5,fontWeight:FontWeight.w700,color:Color(0xff9aa4aa))),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          )),
        ),
      ),
    );
  }
}
String vehicleName(dynamic type)=>({'motorcycle':'موتور','pickup':'وانت','van':'ون','other':'سایر'})[type]??'تعیین‌نشده';
class Home extends StatefulWidget{const Home({super.key});@override State<Home> createState()=>_HomeState();}
class _HomeState extends State<Home>{int tab=0;Map<String,dynamic>? driver,activeShift;List<Map<String,dynamic>> jobs=[];List<Map<String,dynamic>> vehicles=[];List<Map<String,dynamic>> branches=[];List<Map<String,dynamic>> supportInvites=[];List<Map<String,dynamic>> earningsHistory=[];List<Map<String,dynamic>> settlements=[];List<Map<String,dynamic>> shoppingMissions=[];List<Map<String,dynamic>> ledgerEntries=[];Map<String,dynamic>? latestGps;Map<String,dynamic>? earnings;String? selectedVehicleId,selectedBranchId;bool shift=false,loading=true,alertsBound=false;String msg='';Timer? gpsRefreshTimer;Timer? missionPollTimer;@override void initState(){super.initState();load();gpsRefreshTimer=Timer.periodic(const Duration(seconds:30),(_)=>refreshGpsStatus());}@override void dispose(){gpsRefreshTimer?.cancel();missionPollTimer?.cancel();super.dispose();}Future<void> refreshGpsStatus()async{if(!mounted||driver==null)return;try{final rows=await db.from('location_pings').select('recorded_at,received_at,lat,lng,accuracy_m').eq('driver_id',driver!['id']).order('received_at',ascending:false).limit(1);if(!mounted)return;setState(()=>latestGps=rows.isEmpty?null:Map<String,dynamic>.from(rows.first));}catch(_){}}Future<Position> gps()async{if(!await Geolocator.isLocationServiceEnabled())throw Exception('GPS خاموش است');var p=await Geolocator.checkPermission();if(p==LocationPermission.denied)p=await Geolocator.requestPermission();if(p==LocationPermission.denied||p==LocationPermission.deniedForever)throw Exception('مجوز GPS لازم است');return Geolocator.getCurrentPosition();}
Future<void> load()async{try{final u=db.auth.currentUser!;final d=await db.from('drivers').select().eq('user_id',u['id']).maybeSingle();if(d==null){setState(() { msg='پرونده پیک به حساب ورود متصل نیست.'; loading=false; });return;}if(d['is_active']==false){await db.auth.signOut();setState((){msg='حساب پیک غیرفعال است؛ برای فعال‌سازی با مدیر تماس بگیرید.';loading=false;});return;}final s=await db.from('shifts').select().eq('driver_id',d['id']).eq('status','active').maybeSingle();final gpsRows=await db.from('location_pings').select('recorded_at,received_at,lat,lng,accuracy_m').eq('driver_id',d['id']).order('received_at',ascending:false).limit(1);final latest=gpsRows.isEmpty?null:Map<String,dynamic>.from(gpsRows.first);final v=await db.from('vehicles').select('id,vehicle_type,plate_number,label').eq('driver_id',d['id']).eq('is_active',true);final b=d['home_branch_id']==null?[]:await db.from('branches').select('id,name,address,radius_m').eq('id',d['home_branch_id']).eq('is_active',true);final invites=await db.from('branch_support_request_drivers').select('id,status,invited_at,branch_support_requests(id,status,cargo_description,vehicle_type,created_at,orders(order_number,customers(full_name,address)))').eq('driver_id',d['id']).eq('status','accepted').order('invited_at',ascending:false);final en=await db.from('route_earnings').select('final_amount_toman,tip_toman,approved').eq('driver_id',d['id']).eq('approved',true).limit(1000);final sm=await db.from('shopping_missions').select('id,mission_code,destination,description,destination_latitude,destination_longitude,scheduled_at,fare_toman,status,created_at').eq('courier_id',u['id']).order('created_at',ascending:false).limit(30);final le=await db.from('ledger_entries').select('amount_toman,created_at').eq('courier_id',u['id']).eq('entry_type','shopping_mission_fare').order('created_at',ascending:false).limit(1000);final eh=await db.from('assignments').select('id,completed_at,route_earnings(final_amount_toman,tip_toman,approved)').eq('driver_id',d['id']).eq('status','completed').order('completed_at',ascending:false).limit(1000);final st=await db.from('daily_settlement_summary').select('settlement_date,assignment_count,stop_count,package_count,fare_total_toman,tip_total_toman,total_toman,shopping_mission_count,shopping_mission_total_toman,settled_at').eq('driver_id',d['id']).order('settlement_date',ascending:false).limit(30);final a=await db.from('assignments').select('id,status,dispatch_branch_id,vehicle_id,cargo_weight_kg,cargo_volume_l,cargo_notes,vehicle_change_requested,vehicle_change_note,vehicles(vehicle_type,plate_number,label),assignment_stops(id,stop_order,status,orders(order_number,package_count,customers(full_name,address,lat,lng)))').eq('driver_id',d['id']).inFilter('status',['offered','accepted','in_progress','returning']);setState(() { driver=d; activeShift=s; shift=s!=null; jobs=List<Map<String,dynamic>>.from(a);vehicles=List<Map<String,dynamic>>.from(v);branches=List<Map<String,dynamic>>.from(b);supportInvites=List<Map<String,dynamic>>.from(invites);earningsHistory=List<Map<String,dynamic>>.from(eh);settlements=List<Map<String,dynamic>>.from(st);shoppingMissions=List<Map<String,dynamic>>.from(sm);ledgerEntries=List<Map<String,dynamic>>.from(le);latestGps=latest;earnings={'fare':en.fold<int>(0,(n,x)=>n+(x['final_amount_toman'] as int? ?? 0))+le.fold<int>(0,(n,x)=>n+(x['amount_toman'] as int? ?? 0)),'tips':en.fold<int>(0,(n,x)=>n+(x['tip_toman'] as int? ?? 0))};if(s!=null){selectedVehicleId=s['vehicle_id']?.toString();selectedBranchId=s['branch_id']?.toString();}selectedBranchId=d['home_branch_id']?.toString();loading=false; });if(s!=null&&!await FlutterBackgroundService().isRunning()){await startTracking(s['id'].toString(),d['id']);}if(driver!=null)subscribeMissionAlerts();}catch(x){setState(() { msg=x.toString(); loading=false; });}}
Future<void> requestShoppingMissionFare(String missionId)async{try{await db.rpc('driver_request_shopping_mission_fare',params:{'p_mission_id':missionId});await load();}catch(e){setState(()=>msg=e.toString());}}
Future<void> respondShoppingMission(String missionId,bool accept)async{try{await db.rpc('driver_respond_shopping_mission',params:{'p_mission_id':missionId,'p_accept':accept});await load();}catch(e){setState(()=>msg=e.toString());}}
Future<void> startShoppingMission(String missionId)async{try{await db.rpc('driver_start_shopping_mission',params:{'p_mission_id':missionId});await load();}catch(e){setState(()=>msg=e.toString());}}
Future<void> completeShoppingMission(String missionId)async{try{await db.rpc('driver_complete_shopping_mission',params:{'p_mission_id':missionId});await load();}catch(e){setState(()=>msg=e.toString());}}
Future<void> checkin()async{try{final p=await gps();if(vehicles.isNotEmpty&&selectedVehicleId==null)throw Exception('ابتدا وسیله نقلیه را انتخاب کنید');if(driver?['home_branch_id']==null||selectedBranchId==null)throw Exception('شعبه اصلی برای پرونده شما تعیین نشده است؛ با مدیر تماس بگیرید');final shiftId=await db.rpc('driver_start_shift',params:{'p_lat':p.latitude,'p_lng':p.longitude,'p_vehicle_id':selectedVehicleId,'p_branch_id':selectedBranchId});await startTracking(shiftId.toString(),driver!['id']);await load();}catch(x){setState(()=>msg=x.toString());}}
Future<void> stopShift()async{try{if(activeShift==null)throw Exception('شیفت فعالی پیدا نشد');Position? p;try{p=await gps();}catch(_){p=null;}await db.rpc('driver_finish_shift',params:{'p_shift_id':activeShift!['id'],'p_lat':p?.latitude,'p_lng':p?.longitude});FlutterBackgroundService().invoke('stop');await load();if(p==null&&mounted)setState(()=>msg='شیفت پایان یافت؛ به دلیل در دسترس نبودن GPS، مختصات پایان ثبت نشد.');}catch(x){if(mounted)setState(()=>msg=x.toString());}}
Future<void> openNavigation(Map customer)async{final lat=customer['lat'],lng=customer['lng'];if(lat==null||lng==null){setState(()=>msg='مختصات مقصد برای مسیریابی ثبت نشده است');return;}try{final p=await gps();final uri=Uri.https('nshn.ir','/',{'origin':'${p.latitude},${p.longitude}','destination':'$lat,$lng','vehicle':'d'});if(!await launchUrl(uri,mode:LaunchMode.externalApplication)){setState(()=>msg='بازکردن مسیر در نشان ممکن نشد');}}catch(x){setState(()=>msg='مسیریابی نشان انجام نشد: $x');}}
Future<void> subscribeMissionAlerts()async{
  if(alertsBound)return;alertsBound=true;
  final seenAssignments=<String>{},seenInvites=<String>{},seenShopping=<String>{};
  var polling=false;
  Future<void> poll()async{
    if(!mounted||driver==null||polling)return;
    polling=true;
    var refreshNeeded=false;
    try{
      final offers=await db.from('assignments').select('id,status').eq('driver_id',driver!['id']).eq('status','offered');
      for(final item in offers){final id=item['id'].toString();if(seenAssignments.add(id)){refreshNeeded=true;const android=AndroidNotificationDetails('mission_alerts','مأموریت جدید',importance:Importance.max,priority:Priority.high);await FlutterLocalNotificationsPlugin().show(id.hashCode,'مأموریت جدید','یک مأموریت برای شما ثبت شد',const NotificationDetails(android:android));}}
      final invites=await db.from('branch_support_request_drivers').select('id,status').eq('driver_id',driver!['id']).eq('status','accepted');
      for(final item in invites){final id=item['id'].toString();if(seenInvites.add(id)){refreshNeeded=true;const android=AndroidNotificationDetails('support_invites','دعوت همکاری بین شعبه‌ای',importance:Importance.max,priority:Priority.high);await FlutterLocalNotificationsPlugin().show(id.hashCode,'دعوت همکاری از شعبه دیگر','یک شعبه برای همکاری از شما دعوت کرده است',const NotificationDetails(android:android));}}
      final shopping=await db.from('shopping_missions').select('id,status,mission_code').eq('courier_id',driver!['user_id']).inFilter('status',['awaiting_fare','offered']);
      for(final item in shopping){final key=item['id'].toString()+'-'+item['status'].toString();if(seenShopping.add(key)){refreshNeeded=true;const android=AndroidNotificationDetails('shopping_missions','سفر فروشگاهی',importance:Importance.max,priority:Priority.high);await FlutterLocalNotificationsPlugin().show(key.hashCode,item['status']=='offered'?'کرایه سفر فروشگاهی اعلام شد':'سفر فروشگاهی جدید',item['mission_code']?.toString()??'یک مأموریت فروشگاهی برای شما ثبت شده است',const NotificationDetails(android:android));}}
      if(refreshNeeded)await load();
    }catch(_){
    }finally{polling=false;}
  }
  await poll();
  missionPollTimer=Timer.periodic(const Duration(seconds:15),(_)=>poll());
}
Future<void> updateStop(Map s,String status)async{try{Position? p;if(status=='delivered')p=await gps();String? reason;if(status=='failed'){final c=TextEditingController();reason=await showDialog<String>(context:context,builder:(ctx)=>AlertDialog(title:const Text('علت عدم تحویل'),content:TextField(controller:c,maxLines:3,decoration:const InputDecoration(hintText:'علت را وارد کنید')),actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('انصراف')),FilledButton(onPressed:()=>Navigator.pop(ctx,c.text.trim()),child:const Text('ثبت'))]));if(reason==null)return;if(reason.isEmpty)throw Exception('ثبت علت عدم تحویل الزامی است');}await db.rpc('driver_update_stop',params:{'p_stop_id':s['id'],'p_status':status,'p_reason':reason,'p_driver_note':null,'p_lat':p?.latitude,'p_lng':p?.longitude});await load();}catch(x){setState(()=>msg=x.toString());}}
Future<String?> _declineReason()async{
  const reasons=['وسیله نقلیه خراب است','ظرفیت حمل کافی نیست','مشکل جسمی یا اضطراری دارم','در حال انجام مأموریت قبلی هستم','خارج از محدوده توانایی یا وسیله من است','سایر موارد'];
  final selected=await showDialog<String>(context:context,builder:(ctx)=>AlertDialog(title:const Text('علت رد مأموریت'),content:Column(mainAxisSize:MainAxisSize.min,children:reasons.map((reason)=>ListTile(title:Text(reason),onTap:()=>Navigator.pop(ctx,reason))).toList()),actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('انصراف'))]));
  if(selected==null||selected!='سایر موارد')return selected;
  final note=TextEditingController();
  return showDialog<String>(context:context,builder:(ctx)=>AlertDialog(title:const Text('توضیح علت رد'),content:TextField(controller:note,maxLines:3,decoration:const InputDecoration(hintText:'علت را کوتاه توضیح دهید')),actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('انصراف')),FilledButton(onPressed:()=>Navigator.pop(ctx,note.text.trim().isEmpty?null:'سایر موارد: ${note.text.trim()}'),child:const Text('ثبت'))]));
}
Future<void> respondAssignment(String id,bool accept)async{
  try{
    String? reason;
    if(!accept){reason=await _declineReason();if(reason==null)return;}
    await db.rpc('driver_respond_assignment',params:{'p_assignment_id':id,'p_accept':accept,'p_reason':reason});
    await load();
  }catch(x){setState(()=>msg=x.toString());}
}
Future<void> requestVehicleChange(Map<String,dynamic> j)async{final c=TextEditingController();final reason=await showDialog<String>(context:context,builder:(ctx)=>AlertDialog(title:const Text('درخواست تغییر وسیله'),content:TextField(controller:c,maxLines:2,decoration:const InputDecoration(hintText:'دلیل تغییر وسیله را بنویسید')),actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('انصراف')),FilledButton(onPressed:()=>Navigator.pop(ctx,c.text.trim()),child:const Text('ارسال درخواست'))]));if(reason==null)return;if(reason.isEmpty){setState(()=>msg='دلیل درخواست تغییر وسیله الزامی است');return;}try{await db.rpc('driver_request_vehicle_change',params:{'p_assignment_id':j['id'],'p_reason':reason});await load();}catch(x){setState(()=>msg=x.toString());}}
Future<void> startReturn(String id)async{try{await db.rpc('driver_start_return',params:{'p_assignment_id':id});await load();}catch(x){setState(()=>msg=x.toString());}}
Future<void> finishAssignment(String id)async{try{final p=await gps();await db.rpc('driver_finish_assignment',params:{'p_assignment_id':id,'p_lat':p.latitude,'p_lng':p.longitude});await load();}catch(x){setState(()=>msg=x.toString());}}

Widget _homePage(){
  final branch=branches.isEmpty?'شعبه تعیین نشده':branches.first['name']?.toString()??'شعبه اصلی';
  final activeMinutes=activeShift?['started_at']==null?null:DateTime.now().difference(DateTime.parse(activeShift!['started_at'].toString()).toLocal()).inMinutes;
  return ListView(padding:const EdgeInsets.all(16),children:[
    Container(padding:const EdgeInsets.all(20),decoration:BoxDecoration(color:const Color(0xff172d3a),borderRadius:BorderRadius.circular(20)),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      const Text('پنل اختصاصی پیک',style:TextStyle(color:Colors.white70)),
      const SizedBox(height:8),
      Text(driver?['full_name']?.toString()??'پیک',style:const TextStyle(color:Colors.white,fontSize:23,fontWeight:FontWeight.bold)),
      const SizedBox(height:12),
      Text(branch,style:const TextStyle(color:Colors.white)),
      const SizedBox(height:8),
      Row(children:[Icon(shift?Icons.radio_button_checked:Icons.radio_button_unchecked,color:shift?Colors.greenAccent:Colors.white70,size:16),const SizedBox(width:8),Text(shift?'شیفت فعال':'خارج از شیفت',style:const TextStyle(color:Colors.white))]),
      if(activeMinutes!=null) Padding(padding:const EdgeInsets.only(top:6),child:Text('مدت حضور: ${activeMinutes~/60} ساعت و ${activeMinutes%60} دقیقه',style:const TextStyle(color:Colors.white70))),
    ])),
    const SizedBox(height:12),
    Builder(builder:(context){
      final received=DateTime.tryParse(latestGps?['received_at']?.toString()??'')?.toLocal();
      final age=received==null?null:DateTime.now().difference(received).inSeconds;
      final label=latestGps==null?'هنوز موقعیتی ثبت نشده':(age!=null&&age>=0&&age<=90)?'GPS زنده':(age!=null&&age>=0&&age<=300)?'GPS با تأخیر':'GPS قدیمی';
      final color=latestGps==null?Colors.grey:(age!=null&&age>=0&&age<=90)?Colors.green:(age!=null&&age>=0&&age<=300)?Colors.orange:Colors.red;
      final stamp=received==null?'':received.toString().substring(0,16);
      return Card(child:ListTile(
        leading:Icon(Icons.gps_fixed,color:color),
        title:Text('وضعیت موقعیت: $label',style:const TextStyle(fontWeight:FontWeight.w600)),
        subtitle:Text(latestGps==null?'پس از شروع شیفت، موقعیت در این بخش نمایش داده می‌شود':'آخرین دریافت سرور: $stamp · دقت: ${latestGps?['accuracy_m']??'—'} متر'),
        trailing:Icon(Icons.circle,size:10,color:color),
      ));
    }),
    const SizedBox(height:14),
    Card(child:Padding(padding:const EdgeInsets.all(12),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      Text(shift?'حضور شما ثبت شده است':'برای شروع کار در شعبه اصلی حضور خود را ثبت کنید',style:const TextStyle(fontWeight:FontWeight.w600)),
      const SizedBox(height:10),
      if(!shift&&vehicles.isNotEmpty) DropdownButtonFormField<String>(value:selectedVehicleId,decoration:const InputDecoration(labelText:'وسیله نقلیه'),items:vehicles.map((v)=>DropdownMenuItem(value:v['id'].toString(),child:Text('${v['label']??vehicleName(v['vehicle_type'])} ${v['plate_number']??''}'))).toList(),onChanged:(v)=>setState(()=>selectedVehicleId=v)),
      const SizedBox(height:8),
      FilledButton.icon(onPressed:driver==null?null:(shift?stopShift:checkin),icon:Icon(shift?Icons.logout:Icons.login),label:Text(shift?'پایان شیفت':'اعلام حضور')),
    ]))),
    if(msg.isNotEmpty) Card(child:Padding(padding:const EdgeInsets.all(12),child:Text(msg,style:const TextStyle(color:Colors.red)))),
    Card(child:ListTile(leading:const Icon(Icons.assignment_outlined),title:const Text('مأموریت‌های فعال'),trailing:Text('${jobs.length}'),onTap:()=>setState(()=>tab=1))),
    Card(child:ListTile(leading:const Icon(Icons.account_balance_wallet_outlined),title:const Text('درآمد تأییدشده'),subtitle:Text('کرایه: ${earnings?['fare']??0} تومان · انعام: ${earnings?['tips']??0} تومان'),onTap:()=>setState(()=>tab=3))),
  ]);
}
Widget _missionsPage(){
  return ListView(padding:const EdgeInsets.all(16),children:[
    const Text('مأموریت من',style:TextStyle(fontSize:21,fontWeight:FontWeight.bold)),
    if(supportInvites.isNotEmpty) ...[
      const SizedBox(height:10),
      const Text('دعوت همکاری از شعبه دیگر',style:TextStyle(fontWeight:FontWeight.bold)),
      for(final inv in supportInvites) Card(child:Padding(padding:const EdgeInsets.all(14),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        Text('درخواست پشتیبانی · ${inv['branch_support_requests']?['orders']?['order_number']??'سفارش'}',style:const TextStyle(fontWeight:FontWeight.bold)),
        Text('بار: ${inv['branch_support_requests']?['cargo_description']??'ثبت نشده'} · وسیله: ${vehicleName(inv['branch_support_requests']?['vehicle_type'])}'),
        const SizedBox(height:8),
        const Text('مدیر شعبه تأمین‌کننده اعزام را تأیید کرده است. مأموریت پس از تخصیص در فهرست مأموریت‌ها قرار می‌گیرد و اجرای آن الزامی است. پیک حق رد یا لغو این دستور را ندارد.',style:TextStyle(color:Colors.black54)),
      ]))),
    ],
    if(shoppingMissions.isNotEmpty) ...[
      const SizedBox(height:18),
      const Text('سفرهای فروشگاهی',style:TextStyle(fontWeight:FontWeight.bold,fontSize:17)),
      for(final m in shoppingMissions) Card(child:Padding(padding:const EdgeInsets.all(14),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        Text(m['mission_code']?.toString()??'سفر فروشگاهی',style:const TextStyle(fontWeight:FontWeight.bold,fontSize:16)),
        Text('مقصد: ${m['destination']??'ثبت نشده'}'),
        Text('شرح: ${m['description']??'—'}'),
        Text('زمان: ${m['scheduled_at']??'—'}'),
        if(m['fare_toman']!=null) Text('کرایه توافق‌شده: ${m['fare_toman']} تومان'),
        Text('وضعیت: ${({'awaiting_fare':'در انتظار استعلام کرایه','fare_requested':'درخواست کرایه ارسال شد','offered':'کرایه اعلام شد','accepted':'پذیرفته شد','in_progress':'در حال انجام','completed':'تکمیل شد','declined':'رد شد','cancelled':'لغو شد'})[m['status']]??m['status']}'),
        Wrap(spacing:8,children:[
          if(m['status']=='awaiting_fare') OutlinedButton(onPressed:()=>requestShoppingMissionFare(m['id']),child:const Text('درخواست استعلام کرایه')),
          if(m['status']=='offered') FilledButton(onPressed:()=>respondShoppingMission(m['id'],true),child:const Text('قبول مأموریت')),
          if(m['status']=='offered') OutlinedButton(onPressed:()=>respondShoppingMission(m['id'],false),child:const Text('رد مأموریت')),
          if(m['status']=='accepted') FilledButton(onPressed:()=>startShoppingMission(m['id']),child:const Text('شروع سفر')),
          if(m['status']=='in_progress') FilledButton(onPressed:()=>completeShoppingMission(m['id']),child:const Text('اتمام سفر')),
          if(m['destination_latitude']!=null&&m['destination_longitude']!=null&&(m['status']=='accepted'||m['status']=='in_progress')) OutlinedButton(onPressed:()=>openNavigation({'lat':m['destination_latitude'],'lng':m['destination_longitude']}),child:const Text('مسیریابی نشان')),
        ]),
      ]))),
    ],
    if(jobs.isEmpty&&shoppingMissions.isEmpty) const Padding(padding:EdgeInsets.all(24),child:Text('در حال حاضر مأموریتی ندارید')),
    for(final j in jobs) Card(child:Padding(padding:const EdgeInsets.all(14),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      Text('مأموریت ${j['id'].toString().substring(0,8)}',style:const TextStyle(fontWeight:FontWeight.bold,fontSize:16)),
      Text('وضعیت: ${j['status']}'),
      Text('وسیله: ${vehicleName(j['vehicles']?['vehicle_type'])} ${j['vehicles']?['plate_number']??''}'),
      if((j['cargo_notes']??'').toString().isNotEmpty) Text('توضیحات: ${j['cargo_notes']}'),
      Wrap(spacing:8,children:[
        if(j['status']=='offered') FilledButton(onPressed:()=>respondAssignment(j['id'],true),child:Text(driver?['home_branch_id']!=j['dispatch_branch_id']?'تأیید دریافت دستور':'قبول مأموریت')),
        if(j['status']=='offered'&&driver?['home_branch_id']==j['dispatch_branch_id']) OutlinedButton(onPressed:()=>respondAssignment(j['id'],false),child:const Text('رد مأموریت')),
        if(j['status']=='offered'||j['status']=='accepted') OutlinedButton(onPressed:()=>requestVehicleChange(j),child:const Text('درخواست تغییر وسیله')),
        if(j['status']=='accepted'||j['status']=='in_progress') OutlinedButton(onPressed:()=>startReturn(j['id']),child:const Text('شروع بازگشت')),
        if(j['status']=='returning') FilledButton(onPressed:()=>finishAssignment(j['id']),child:const Text('ثبت بازگشت و پایان مأموریت')),
      ]),
      const Divider(),
      for(final raw in (j['assignment_stops'] as List? ?? []))
        Builder(builder:(context){
          final stop=Map<String,dynamic>.from(raw);
          final order=stop['orders'] as Map? ?? {};
          final customer=order['customers'] as Map? ?? {};
          final stops=j['assignment_stops'] as List;
          final delivered=stops.where((x)=>x['status']=='delivered'||x['status']=='failed').length;
          return ListTile(contentPadding:EdgeInsets.zero,title:Text('${stop['stop_order']} از ${stops.length} · ${customer['full_name']??'مشتری'}'),subtitle:Text('${delivered} از ${stops.length} مقصد تعیین تکلیف شده\n${customer['address']??''}'),isThreeLine:true,trailing:PopupMenuButton<String>(onSelected:(v)=>updateStop(stop,v),itemBuilder:(_)=>[
            if(stop['status']=='pending') const PopupMenuItem(value:'arrived',child:Text('رسیدم')),
            if(stop['status']=='arrived') const PopupMenuItem(value:'delivered',child:Text('تحویل شد')),
            if(stop['status']=='arrived') const PopupMenuItem(value:'failed',child:Text('تحویل ناموفق')),
          ]));
        }),
    ]))),
  ]);
}
Widget _navigationPage(){
  final active=jobs.where((j)=>['accepted','in_progress','returning'].contains(j['status'])).toList();
  return ListView(padding:const EdgeInsets.all(16),children:[
    const Text('مسیریابی',style:TextStyle(fontSize:21,fontWeight:FontWeight.bold)),
    const SizedBox(height:8),
    const Text('برای هر مقصد، مسیر در نشان باز می‌شود. موقعیت زنده در زمان شیفت ثبت می‌شود.'),
    if(active.isEmpty) const Padding(padding:EdgeInsets.all(24),child:Text('مأموریت فعالی برای مسیریابی وجود ندارد')),
    for(final j in active) Card(child:Padding(padding:const EdgeInsets.all(12),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      Text('مأموریت ${j['id'].toString().substring(0,8)}',style:const TextStyle(fontWeight:FontWeight.bold)),
      for(final raw in (j['assignment_stops'] as List? ?? []))
        Builder(builder:(context){
          final stop=Map<String,dynamic>.from(raw);
          final order=stop['orders'] as Map? ?? {};
          final customer=order['customers'] as Map? ?? {};
          return ListTile(title:Text('${stop['stop_order']} · ${customer['full_name']??'مقصد'}'),subtitle:Text(customer['address']?.toString()??'نشانی ثبت نشده'),trailing:IconButton(tooltip:'مسیریابی نشان',onPressed:()=>openNavigation(customer),icon:const Icon(Icons.navigation)));
        }),
    ]))),
  ]);
}
Widget _earningsPage(){
  final fare=earnings?['fare']??0;
  final tips=earnings?['tips']??0;
  final now=DateTime.now();
  var dailyFare=0,dailyTips=0,dailyCount=0,monthlyFare=0,monthlyTips=0,monthlyCount=0;
  for(final row in earningsHistory){
    final completed=row['completed_at'];
    if(completed==null)continue;
    final date=DateTime.tryParse(completed.toString())?.toLocal();
    if(date==null)continue;
    final raw=row['route_earnings'];
    final item=raw is List?(raw.isEmpty?null:raw.first):raw is Map?raw:null;
    if(item==null||!isApprovedEarning(item['approved']))continue;
    final rowFare=(item['final_amount_toman'] as num? ?? 0).toInt();
    final rowTips=(item['tip_toman'] as num? ?? 0).toInt();
    if(date.year==now.year&&date.month==now.month){
      monthlyFare+=rowFare;monthlyTips+=rowTips;monthlyCount++;
      if(date.day==now.day){dailyFare+=rowFare;dailyTips+=rowTips;dailyCount++;}
    }
  }
  for(final row in ledgerEntries){
    final date=DateTime.tryParse((row['created_at']??'').toString())?.toLocal();
    if(date==null)continue;
    final amount=(row['amount_toman'] as num? ?? 0).toInt();
    if(date.year==now.year&&date.month==now.month){
      monthlyFare+=amount;monthlyCount++;
      if(date.day==now.day){dailyFare+=amount;dailyCount++;}
    }
  }
  return ListView(padding:const EdgeInsets.all(16),children:[
    const Text('درآمد من',style:TextStyle(fontSize:21,fontWeight:FontWeight.bold)),
    const SizedBox(height:12),
    Card(child:ListTile(leading:const Icon(Icons.payments_outlined),title:const Text('کرایه تأییدشده'),trailing:Text('$fare تومان',style:const TextStyle(fontWeight:FontWeight.bold)))),
    Card(child:ListTile(leading:const Icon(Icons.volunteer_activism_outlined),title:const Text('انعام تأییدشده'),trailing:Text('$tips تومان',style:const TextStyle(fontWeight:FontWeight.bold)))),
    Card(child:ListTile(leading:const Icon(Icons.account_balance_wallet),title:const Text('جمع کل تأییدشده'),trailing:Text('${fare+tips} تومان',style:const TextStyle(fontWeight:FontWeight.bold)))),
    const SizedBox(height:8),
    const Text('گزارش عملکرد',style:TextStyle(fontWeight:FontWeight.bold)),
    Card(child:ListTile(title:const Text('امروز'),subtitle:Text('$dailyCount مأموریت'),trailing:Text('${dailyFare+dailyTips} تومان'))),
    Card(child:ListTile(title:const Text('این ماه'),subtitle:Text('$monthlyCount مأموریت'),trailing:Text('${monthlyFare+monthlyTips} تومان'))),
    const SizedBox(height:8),
    const Text('ریز درآمد مأموریت‌ها',style:TextStyle(fontWeight:FontWeight.bold)),
    if(earningsHistory.isEmpty) const Card(child:ListTile(title:Text('هنوز مأموریت تکمیل‌شده‌ای برای نمایش وجود ندارد'))),
    for(final row in earningsHistory.take(10)) Builder(builder:(context){
      final raw=row['route_earnings'];
      final item=raw is List?(raw.isEmpty?null:raw.first):raw is Map?raw:null;
      final date=DateTime.tryParse(row['completed_at']?.toString()??'')?.toLocal();
      final dateLabel=date==null?'تاریخ ثبت نشده':date.toString().substring(0,16);
      final approved=item is Map&&isApprovedEarning(item['approved']);
      final rowFare=approved?(item['final_amount_toman'] as num? ?? 0).toInt():0;
      final rowTip=approved?(item['tip_toman'] as num? ?? 0).toInt():0;
      return Card(child:ListTile(
        leading:const Icon(Icons.receipt_long_outlined),
        title:Text('مأموریت ${row['id'].toString().substring(0,8)}'),
        subtitle:Text('$dateLabel · ${approved?'کرایه $rowFare تومان · انعام $rowTip تومان':'ثبت مالی نشده'}'),
        trailing:Text(approved?'تأییدشده':'در انتظار ثبت'),
      ));
    }),
    const SizedBox(height:8),
    const Text('وضعیت تسویه',style:TextStyle(fontWeight:FontWeight.bold)),
    if(settlements.isEmpty) const Card(child:ListTile(leading:Icon(Icons.hourglass_empty),title:Text('هنوز تسویه‌ای توسط مدیر ثبت نشده است'))),
    for(final settlement in settlements.take(5)) Card(child:ListTile(
      leading:const Icon(Icons.receipt_long_outlined),
      title:Text('تسویه ${settlement['settlement_date']}'),
      subtitle:Text('${settlement['assignment_count']} مأموریت عادی · ${settlement['shopping_mission_count']??0} سفر فروشگاهی · ${settlement['package_count']} بسته · کرایه فروشگاهی ${settlement['shopping_mission_total_toman']??0} تومان'),
      trailing:Text('${settlement['total_toman']} تومان'),
    )),
    const Padding(padding:EdgeInsets.all(12),child:Text('مبالغ از مأموریت‌های تکمیل‌شده و کرایه/انعام تأییدشده سرور محاسبه می‌شوند. وضعیت تسویه نهایی را مدیر مجموعه ثبت می‌کند.',style:TextStyle(color:Colors.black54))),
  ]);
}
Widget _accountPage(){
  final branch=branches.isEmpty?'ثبت نشده':branches.first['name']?.toString()??'ثبت نشده';
  final matches=vehicles.where((v)=>v['id'].toString()==selectedVehicleId).toList();
  final vehicle=matches.isEmpty?null:matches.first;
  return ListView(padding:const EdgeInsets.all(16),children:[
    const Text('حساب کاربری',style:TextStyle(fontSize:21,fontWeight:FontWeight.bold)),
    Card(child:Column(children:[
      ListTile(leading:const Icon(Icons.person_outline),title:const Text('نام و نام خانوادگی'),subtitle:Text(driver?['full_name']?.toString()??'—')),
      ListTile(leading:const Icon(Icons.phone_outlined),title:const Text('شماره موبایل'),subtitle:Text(db.auth.currentUser?['phone']??driver?['phone']?.toString()??'—')),
      ListTile(leading:const Icon(Icons.store_outlined),title:const Text('شعبه اصلی'),subtitle:Text(branch)),
      ListTile(leading:const Icon(Icons.two_wheeler),title:const Text('وسیله نقلیه'),subtitle:Text(vehicle==null?'تعیین نشده':'${vehicle['label']??vehicleName(vehicle['vehicle_type'])} ${vehicle['plate_number']??''}')),
      ListTile(leading:const Icon(Icons.verified_user_outlined),title:const Text('وضعیت حساب'),subtitle:Text(driver?['is_active']==false?'غیرفعال':'فعال')),
    ])),
    Card(child:ListTile(leading:const Icon(Icons.logout),title:const Text('خروج از حساب'),onTap:()async{if(shift){setState(()=>msg='برای حفظ ثبت موقعیت، ابتدا پایان شیفت را ثبت کنید.');return;}await db.auth.signOut();})),
  ]);
}
@override
Widget build(BuildContext c) {
  const titles=['خانه','مأموریت من','مسیریابی','درآمد من','حساب کاربری'];
  final pages=[_homePage(),_missionsPage(),_navigationPage(),_earningsPage(),_accountPage()];
  return Scaffold(
    appBar:AppBar(leadingWidth:56,leading:Padding(padding:const EdgeInsetsDirectional.only(start:12,top:9,bottom:9),child:SvgPicture.asset('assets/fleet-mark.svg',fit:BoxFit.contain)),title:Text(titles[tab],style:const TextStyle(fontWeight:FontWeight.w700)),actions:[IconButton(onPressed:load,icon:const Icon(Icons.refresh))]),
    body:RefreshIndicator(onRefresh:load,child:IndexedStack(index:tab,children:pages)),
    bottomNavigationBar:NavigationBar(selectedIndex:tab,onDestinationSelected:(value)=>setState(()=>tab=value),destinations:const[
      NavigationDestination(icon:Icon(Icons.home_outlined),selectedIcon:Icon(Icons.home),label:'خانه'),
      NavigationDestination(icon:Icon(Icons.assignment_outlined),selectedIcon:Icon(Icons.assignment),label:'مأموریت'),
      NavigationDestination(icon:Icon(Icons.navigation_outlined),selectedIcon:Icon(Icons.navigation),label:'مسیریابی'),
      NavigationDestination(icon:Icon(Icons.account_balance_wallet_outlined),selectedIcon:Icon(Icons.account_balance_wallet),label:'درآمد'),
      NavigationDestination(icon:Icon(Icons.person_outline),selectedIcon:Icon(Icons.person),label:'حساب'),
    ]),
  );
}

}

Future<void> startTracking(String shift,String driver)async{final prefs=await SharedPreferences.getInstance();final queued=prefs.getStringList('gps_queue')??<String>[];await prefs.setStringList('gps_queue',filterGpsQueueForShift(queued,shift));await prefs.setString('tracking_shift_id',shift);await prefs.setString('tracking_driver_id',driver);const ch=AndroidNotificationChannel('fleet_gps','ردیابی شیفت',description:'موقعیت‌یابی فقط در شیفت فعال',importance:Importance.low);await FlutterLocalNotificationsPlugin().resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()?.createNotificationChannel(ch);final svc=FlutterBackgroundService();await svc.configure(androidConfiguration:AndroidConfiguration(onStart:trackingEntry,autoStart:false,isForegroundMode:true,notificationChannelId:'fleet_gps',initialNotificationTitle:'شیفت فعال',initialNotificationContent:'ثبت موقعیت هنگام شیفت',foregroundServiceNotificationId:411),iosConfiguration:IosConfiguration());await svc.startService();svc.invoke('start',{'shift':shift,'driver':driver});}
@pragma('vm:entry-point')
void trackingEntry(ServiceInstance svc) async {
  DartPluginRegistrant.ensureInitialized();
   final prefs = await SharedPreferences.getInstance();
  String? shift = prefs.getString('tracking_shift_id');
  String? driver = prefs.getString('tracking_driver_id');
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
  Timer? trackingTimer;
  var uploading = false;

  svc.on('start').listen((event) async {
    final data = event ?? <String, dynamic>{};
    if (data['shift'] != null) {
      shift = data['shift'].toString();
      await prefs.setString('tracking_shift_id', shift!);
    }
    if (data['driver'] != null) {
      driver = data['driver'].toString();
      await prefs.setString('tracking_driver_id', driver!);
    }
  });

  var stopped=false;
  Future<void> stopTracking()async{
    if(stopped)return;
    stopped=true;
    trackingTimer?.cancel();
    await prefs.remove('tracking_shift_id');
    await prefs.remove('tracking_driver_id');
    await prefs.remove('gps_queue');
    client.close(force:true);
    svc.stopSelf();
  }
  svc.on('stop').listen((_) async {
    await stopTracking();
  });

  Future<void> captureAndUpload() async {
    if (stopped || uploading || shift == null || driver == null) return;
    uploading = true;
    try {
      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 15),
        ),
      );
      final queue = prefs.getStringList('gps_queue') ?? <String>[];
      final pingId = '${DateTime.now().microsecondsSinceEpoch}-${position.latitude}-${position.longitude}';
      if (!queue.any((raw) {
        try {
          return (jsonDecode(raw) as Map<String, dynamic>)['client_ping_id'] == pingId;
        } catch (_) {
          return false;
        }
      })) {
        queue.add(jsonEncode({
          'client_ping_id': pingId,
          'driver_id': driver,
          'shift_id': shift,
          'lat': position.latitude,
          'lng': position.longitude,
          'accuracy_m': position.accuracy,
          'speed_mps': position.speed.isFinite && position.speed >= 0 ? position.speed : null,
          'heading_deg': position.heading.isFinite && position.heading >= 0 && position.heading <= 360 ? position.heading : null,
          'recorded_at': position.timestamp.toUtc().toIso8601String(),
        }));
      }
      if (queue.length > 1000) queue.removeRange(0, queue.length - 1000);
      await prefs.setStringList('gps_queue', queue);

      final token = prefs.getString('peyk_access_token');
      if (token == null || token.isEmpty) return;

      final pending = prefs.getStringList('gps_queue') ?? <String>[];
      final remaining = <String>[];
      for (var index = 0; index < pending.length; index++) {
        if (index >= 50) {
          remaining.addAll(pending.skip(index));
          break;
        }
        final raw = pending[index];
        try {
          final ping = jsonDecode(raw) as Map<String, dynamic>;
          final request = await client.postUrl(Uri.parse('$peykApiUrl/locations/ping')).timeout(const Duration(seconds: 10));
          request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
          request.headers.contentType = ContentType.json;
          request.add(utf8.encode(jsonEncode(ping)));
          final response = await request.close().timeout(const Duration(seconds: 10));
          final responseBody = await utf8.decoder.bind(response).join();
          final payload = jsonDecode(responseBody);
          if (response.statusCode == 401 || response.statusCode == 403) {
            await stopTracking();
            return;
          }
          if (response.statusCode >= 400 && response.statusCode < 500) {
            continue;
          }
          if (response.statusCode != 200 || payload is! Map || payload['ok'] != true) {
            remaining.addAll(pending.skip(index));
            break;
          }
        } catch (_) {
          remaining.addAll(pending.skip(index));
          break;
        }
      }
      await prefs.setStringList('gps_queue', remaining);
    } catch (_) {
      // Preserve the queued points; the next cycle retries them.
    } finally {
      uploading = false;
    }
  }

  await captureAndUpload();
  if(!stopped)trackingTimer = Timer.periodic(const Duration(seconds: 25), (_) => captureAndUpload());
}
