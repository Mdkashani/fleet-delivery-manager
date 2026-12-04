import 'dart:async';
import 'dart:ui';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:geolocator/geolocator.dart';
import 'package:flutter_background_service/flutter_background_service.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

const url=String.fromEnvironment('SUPABASE_URL');
const key=String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');
const storeLatValue=String.fromEnvironment('STORE_LAT',defaultValue:'0');
final storeLat=double.tryParse(storeLatValue)??0;
const storeLngValue=String.fromEnvironment('STORE_LNG',defaultValue:'0');
final storeLng=double.tryParse(storeLngValue)??0;
Future<void> main() async { WidgetsFlutterBinding.ensureInitialized();const init=InitializationSettings(android:AndroidInitializationSettings('@mipmap/ic_launcher'));await FlutterLocalNotificationsPlugin().initialize(init);await FlutterLocalNotificationsPlugin().resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()?.requestNotificationsPermission();if(url.isNotEmpty&&key.isNotEmpty) await Supabase.initialize(url:url,publishableKey:key); runApp(const App()); }
class App extends StatelessWidget { const App({super.key}); @override Widget build(BuildContext c)=>MaterialApp(title:'محمد ششم، پیک',debugShowCheckedModeBanner:false,theme:ThemeData(colorScheme:ColorScheme.fromSeed(seedColor:const Color(0xffc91f32),brightness:Brightness.light),useMaterial3:true,scaffoldBackgroundColor:const Color(0xfff7f7f7),appBarTheme:const AppBarTheme(backgroundColor:Color(0xff151515),foregroundColor:Colors.white,elevation:0,centerTitle:false),cardTheme:CardThemeData(color:Colors.white,elevation:0,margin:const EdgeInsets.only(bottom:12),shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(18),side:const BorderSide(color:Color(0xffe4ebef)))),inputDecorationTheme:InputDecorationTheme(filled:true,fillColor:const Color(0xfff8fbfb),border:OutlineInputBorder(borderRadius:BorderRadius.circular(12),borderSide:const BorderSide(color:Color(0xffdce5e8))),enabledBorder:OutlineInputBorder(borderRadius:BorderRadius.circular(12),borderSide:const BorderSide(color:Color(0xffdce5e8)))),filledButtonTheme:FilledButtonThemeData(style:FilledButton.styleFrom(backgroundColor:const Color(0xffc91f32),foregroundColor:Colors.white,padding:const EdgeInsets.symmetric(horizontal:18,vertical:14),shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(12))))),home:url.isEmpty?const Scaffold(body:Center(child:Text('تنظیم اتصال سرور لازم است'))):const Gate()); }
class Gate extends StatelessWidget { const Gate({super.key}); @override Widget build(BuildContext c)=>StreamBuilder<AuthState>(stream:Supabase.instance.client.auth.onAuthStateChange,builder:(c,s)=>Supabase.instance.client.auth.currentSession==null?const Login():const Home()); }
String normalizeIranianPhone(String raw) {
  var value=raw.replaceAll(RegExp(r'[\\s\\-()]'),'');
  if(value.startsWith('0098')) value='+98${value.substring(4)}';
  else if(value.startsWith('098')) value='+98${value.substring(3)}';
  else if(value.startsWith('98')) value='+${value}';
  else if(value.startsWith('0')) value='+98${value.substring(1)}';
  else if(!value.startsWith('+')) value='+${value}';
  return value;
}
class Login extends StatefulWidget { const Login({super.key}); @override State<Login> createState()=>_LoginState(); }
class _LoginState extends State<Login>{final phone=TextEditingController(),p=TextEditingController();String err='';bool busy=false;Future<void> go()async{setState(()=>busy=true);try{final number=normalizeIranianPhone(phone.text.trim());await Supabase.instance.client.auth.signInWithPassword(phone:number,password:p.text);}catch(x){setState(()=>err=x.toString());}finally{if(mounted)setState(()=>busy=false);}}@override Widget build(BuildContext c)=>Scaffold(body:Center(child:ConstrainedBox(constraints:const BoxConstraints(maxWidth:420),child:Padding(padding:const EdgeInsets.all(24),child:Column(mainAxisSize:MainAxisSize.min,children:[Container(width:76,height:76,decoration:BoxDecoration(color:const Color(0xff151515),borderRadius:BorderRadius.circular(24)),child:const Icon(Icons.route_rounded,size:42,color:Color(0xffc91f32))),const SizedBox(height:14),const Text('محمد ششم، پیک',style:TextStyle(fontSize:24)),const SizedBox(height:8),const Text('ورود با شماره موبایل',style:TextStyle(color:Colors.black54)),TextField(controller:phone,keyboardType:TextInputType.phone,decoration:const InputDecoration(labelText:'شماره موبایل',hintText:'0912xxxxxxx')),TextField(controller:p,obscureText:true,decoration:const InputDecoration(labelText:'رمز عبور')),if(err.isNotEmpty)Text(err,style:const TextStyle(color:Colors.red)),const SizedBox(height:8),FilledButton(onPressed:busy?null:go,child:Text(busy?'در حال ورود':'ورود'))])))));}
String vehicleName(dynamic type)=>({'motorcycle':'موتور','pickup':'وانت','van':'ون','other':'سایر'})[type]??'تعیین‌نشده';
class Home extends StatefulWidget{const Home({super.key});@override State<Home> createState()=>_HomeState();}
class _HomeState extends State<Home>{final db=Supabase.instance.client;Map<String,dynamic>? driver,activeShift;List<Map<String,dynamic>> jobs=[];List<Map<String,dynamic>> vehicles=[];List<Map<String,dynamic>> branches=[];List<Map<String,dynamic>> supportInvites=[];Map<String,dynamic>? earnings;String? selectedVehicleId,selectedBranchId;bool shift=false,loading=true,alertsBound=false;String msg='';@override void initState(){super.initState();load();}Future<Position> gps()async{if(!await Geolocator.isLocationServiceEnabled())throw Exception('GPS خاموش است');var p=await Geolocator.checkPermission();if(p==LocationPermission.denied)p=await Geolocator.requestPermission();if(p==LocationPermission.denied||p==LocationPermission.deniedForever)throw Exception('مجوز GPS لازم است');return Geolocator.getCurrentPosition();}
Future<void> load()async{try{final u=db.auth.currentUser!;final d=await db.from('drivers').select().eq('user_id',u.id).maybeSingle();if(d==null){setState(() { msg='پرونده پیک به حساب ورود متصل نیست.'; loading=false; });return;}final s=await db.from('shifts').select().eq('driver_id',d['id']).eq('status','active').maybeSingle();final v=await db.from('vehicles').select('id,vehicle_type,plate_number,label').eq('driver_id',d['id']).eq('is_active',true);final b=d['home_branch_id']==null?[]:await db.from('branches').select('id,name,address,radius_m').eq('id',d['home_branch_id']).eq('is_active',true);final invites=await db.from('branch_support_request_drivers').select('id,status,invited_at,branch_support_requests(id,status,cargo_description,vehicle_type,created_at,orders(order_number,customers(full_name,address)))').eq('driver_id',d['id']).eq('status','accepted').order('invited_at',ascending:false);final en=await db.from('route_earnings').select('final_amount_toman,tip_toman,approved').eq('driver_id',d['id']).eq('approved',true);final a=await db.from('assignments').select('id,status,dispatch_branch_id,vehicle_id,cargo_weight_kg,cargo_volume_l,cargo_notes,vehicle_change_requested,vehicle_change_note,vehicles(vehicle_type,plate_number,label),assignment_stops(id,stop_order,status,orders(order_number,package_count,customers(full_name,address,lat,lng)))').eq('driver_id',d['id']).inFilter('status',['offered','accepted','in_progress','returning']);setState(() { driver=d; activeShift=s; shift=s!=null; jobs=List<Map<String,dynamic>>.from(a);vehicles=List<Map<String,dynamic>>.from(v);branches=List<Map<String,dynamic>>.from(b);supportInvites=List<Map<String,dynamic>>.from(invites);earnings={'fare':en.fold<int>(0,(n,x)=>n+(x['final_amount_toman'] as int? ?? 0)),'tips':en.fold<int>(0,(n,x)=>n+(x['tip_toman'] as int? ?? 0))};if(s!=null){selectedVehicleId=s['vehicle_id']?.toString();selectedBranchId=s['branch_id']?.toString();}selectedBranchId=d['home_branch_id']?.toString();loading=false; });if(s!=null&&!await FlutterBackgroundService().isRunning()){await startTracking(s['id'].toString(),d['id']);}if(driver!=null)subscribeMissionAlerts();}catch(x){setState(() { msg=x.toString(); loading=false; });}}
Future<void> checkin()async{try{final p=await gps();if(vehicles.isNotEmpty&&selectedVehicleId==null)throw Exception('ابتدا وسیله نقلیه را انتخاب کنید');if(driver?['home_branch_id']==null||selectedBranchId==null)throw Exception('شعبه اصلی برای پرونده شما تعیین نشده است؛ با مدیر تماس بگیرید');final shiftId=await db.rpc('driver_start_shift',params:{'p_lat':p.latitude,'p_lng':p.longitude,'p_vehicle_id':selectedVehicleId,'p_branch_id':selectedBranchId});await startTracking(shiftId.toString(),driver!['id']);await load();}catch(x){setState(()=>msg=x.toString());}}
Future<void> stopShift()async{try{final p=await gps();if(activeShift==null)throw Exception('شیفت فعالی پیدا نشد');await db.rpc('driver_finish_shift',params:{'p_shift_id':activeShift!['id'],'p_lat':p.latitude,'p_lng':p.longitude});FlutterBackgroundService().invoke('stop');await load();}catch(x){setState(()=>msg=x.toString());}}
Future<void> openNavigation(Map customer)async{final lat=customer['lat'],lng=customer['lng'];if(lat==null||lng==null){setState(()=>msg='مختصات مقصد برای مسیریابی ثبت نشده است');return;}try{final p=await gps();final uri=Uri.https('nshn.ir','/',{'origin':'${p.latitude},${p.longitude}','destination':'$lat,$lng','vehicle':'d'});if(!await launchUrl(uri,mode:LaunchMode.externalApplication)){setState(()=>msg='بازکردن مسیر در نشان ممکن نشد');}}catch(x){setState(()=>msg='مسیریابی نشان انجام نشد: $x');}}
Future<void> subscribeMissionAlerts()async{if(alertsBound)return;alertsBound=true;final channel=db.channel('driver-assignment-alerts-${driver?['id']}');channel.onPostgresChanges(event:PostgresChangeEvent.insert,schema:'public',table:'assignments',filter:PostgresChangeFilter(type:PostgresChangeFilterType.eq,column:'driver_id',value:driver?['id']),callback:(payload)async{if(payload.newRecord['status']=='offered'){const android=AndroidNotificationDetails('mission_alerts','مأموریت جدید',importance:Importance.max,priority:Priority.high);await FlutterLocalNotificationsPlugin().show(payload.newRecord['id'].hashCode, 'مأموریت جدید', 'یک مأموریت برای شما ثبت شد',const NotificationDetails(android:android));await load();}}).onPostgresChanges(event:PostgresChangeEvent.insert,schema:'public',table:'branch_support_request_drivers',filter:PostgresChangeFilter(type:PostgresChangeFilterType.eq,column:'driver_id',value:driver?['id']),callback:(payload)async{if(payload.newRecord['status']=='invited'){const android=AndroidNotificationDetails('support_invites','دعوت همکاری بین شعبه‌ای',importance:Importance.max,priority:Priority.high);await FlutterLocalNotificationsPlugin().show(payload.newRecord['id'].hashCode,'دعوت همکاری از شعبه دیگر','یک شعبه برای همکاری از شما دعوت کرده است',const NotificationDetails(android:android));await load();}}).subscribe();}
Future<void> updateStop(Map s,String status)async{try{Position? p;if(status=='delivered')p=await gps();String? reason;if(status=='failed'){final c=TextEditingController();reason=await showDialog<String>(context:context,builder:(ctx)=>AlertDialog(title:const Text('علت عدم تحویل'),content:TextField(controller:c,maxLines:3,decoration:const InputDecoration(hintText:'علت را وارد کنید')),actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('انصراف')),FilledButton(onPressed:()=>Navigator.pop(ctx,c.text.trim()),child:const Text('ثبت'))]));if(reason==null)return;if(reason.isEmpty)throw Exception('ثبت علت عدم تحویل الزامی است');}await db.rpc('driver_update_stop',params:{'p_stop_id':s['id'],'p_status':status,'p_reason':reason,'p_driver_note':null,'p_lat':p?.latitude,'p_lng':p?.longitude});await load();}catch(x){setState(()=>msg=x.toString());}}
Future<void> respondAssignment(String id,bool accept)async{try{String? reason;if(!accept){final c=TextEditingController();reason=await showDialog<String>(context:context,builder:(ctx)=>AlertDialog(title:const Text('علت رد مأموریت'),content:TextField(controller:c,decoration:const InputDecoration(hintText:'علت را وارد کنید')),actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('انصراف')),FilledButton(onPressed:()=>Navigator.pop(ctx,c.text.trim()),child:const Text('ثبت'))]));if(reason==null)return;if(reason.isEmpty)throw Exception('ثبت علت رد الزامی است');}await db.rpc('driver_respond_assignment',params:{'p_assignment_id':id,'p_accept':accept,'p_reason':reason});await load();}catch(x){setState(()=>msg=x.toString());}}
Future<void> requestVehicleChange(Map<String,dynamic> j)async{final c=TextEditingController();final reason=await showDialog<String>(context:context,builder:(ctx)=>AlertDialog(title:const Text('درخواست تغییر وسیله'),content:TextField(controller:c,maxLines:2,decoration:const InputDecoration(hintText:'دلیل تغییر وسیله را بنویسید')),actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('انصراف')),FilledButton(onPressed:()=>Navigator.pop(ctx,c.text.trim()),child:const Text('ارسال درخواست'))]));if(reason==null)return;if(reason.isEmpty){setState(()=>msg='دلیل درخواست تغییر وسیله الزامی است');return;}try{await db.rpc('driver_request_vehicle_change',params:{'p_assignment_id':j['id'],'p_reason':reason});await load();}catch(x){setState(()=>msg=x.toString());}}
Future<void> startReturn(String id)async{try{await db.rpc('driver_start_return',params:{'p_assignment_id':id});await load();}catch(x){setState(()=>msg=x.toString());}}
Future<void> finishAssignment(String id)async{try{final p=await gps();await db.rpc('driver_finish_assignment',params:{'p_assignment_id':id,'p_lat':p.latitude,'p_lng':p.longitude});await load();}catch(x){setState(()=>msg=x.toString());}}
@override
Widget build(BuildContext c) {
  if (loading) {
    return const Scaffold(body: Center(child: CircularProgressIndicator()));
  }
  return Scaffold(
    appBar: AppBar(
      title: const Text('محمد ششم، پیک', style: TextStyle(fontWeight: FontWeight.w700)),
      actions: [
        IconButton(onPressed: () => db.auth.signOut(), icon: const Icon(Icons.logout)),
      ],
    ),
    body: RefreshIndicator(
      onRefresh: load,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xff151515), Color(0xff2b2b2b)],
                begin: Alignment.topRight,
                end: Alignment.bottomLeft,
              ),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('پنل اختصاصی پیک', style: TextStyle(color: Color(0xffffd6da), fontSize: 12)),
                const SizedBox(height: 8),
                Text(driver?['full_name']?.toString() ?? 'پیک',
                    style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.bold)),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Icon(shift ? Icons.radio_button_checked : Icons.radio_button_unchecked,
                        color: shift ? const Color(0xfff26b79) : Colors.white70, size: 16),
                    const SizedBox(width: 7),
                    Text(shift ? 'شیفت فعال' : 'خارج از شیفت', style: const TextStyle(color: Colors.white)),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: ListTile(
                title: Text(shift ? 'پایان فعالیت روزانه' : 'شروع فعالیت روزانه',
                    style: const TextStyle(fontWeight: FontWeight.bold)),
                subtitle: Text(shift
                    ? 'ردیابی فقط تا پایان شیفت فعال است'
                    : 'برای دریافت مأموریت ابتدا حضور خود را ثبت کنید'),
                trailing: FilledButton(
                  onPressed: driver == null ? null : (shift ? stopShift : checkin),
                  child: Text(shift ? 'پایان شیفت' : 'اعلام حضور'),
                ),
              ),
            ),
          ),
          if (branches.isNotEmpty) Card(child: ListTile(leading:const Icon(Icons.store),title:const Text('شعبه اصلی شما'),subtitle:Text(branches.first['name']?.toString()??'شعبه تعیین‌شده'),trailing:const Icon(Icons.lock_outline))),
          if (!shift && vehicles.isNotEmpty) Card(child: Padding(padding: const EdgeInsets.all(12),child: DropdownButtonFormField<String>(value:selectedVehicleId,decoration:const InputDecoration(labelText:'وسیله نقلیه شیفت'),items:vehicles.map((v)=>DropdownMenuItem(value:v['id'].toString(),child:Text('${v['label']??v['vehicle_type']} ${v['plate_number']??''}'))).toList(),onChanged:(v)=>setState(()=>selectedVehicleId=v)))),
          if (earnings != null) Card(child: ListTile(title:const Text('جمع درآمد تأییدشده'),subtitle:Text('کرایه: ${earnings!['fare']} تومان  |  انعام: ${earnings!['tips']} تومان'),leading:const Icon(Icons.account_balance_wallet))),
          if (msg.isNotEmpty) Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text(msg, style: const TextStyle(color: Colors.red)),
          ),
          if (supportInvites.isNotEmpty) ...[const Text('فراخوان پشتیبانی تأییدشده',style:TextStyle(fontSize:18,fontWeight:FontWeight.bold)),for(final inv in supportInvites) Card(child:ListTile(title:Text('فراخوان شعبه دیگر · '+(inv['branch_support_requests']?['orders']?['order_number']?.toString()??'سفارش')),subtitle:Text('بار: '+(inv['branch_support_requests']?['cargo_description']?.toString()??'ثبت نشده')+' · وسیله: '+vehicleName(inv['branch_support_requests']?['vehicle_type'])+'\nمدیر شعبه تأیید کرده است؛ حضور در صورت تخصیص مأموریت الزامی است.'),isThreeLine:true,trailing:const Chip(label:Text('تأییدشده')))),],const Text('مأموریت‌های من', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
          for (final j in jobs)
            Card(
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('مأموریت ${j['id'].toString().substring(0, 8)}',
                            style: const TextStyle(fontWeight: FontWeight.bold)),
                        Text('وضعیت: ${j['status']}'),
                        Text('وسیله مأموریت: ${vehicleName(j['vehicles']?['vehicle_type'])} ${j['vehicles']?['plate_number']??''}',style:const TextStyle(fontWeight:FontWeight.w600)),
                        Text('بار: ${j['cargo_weight_kg']??'—'} کیلوگرم · ${j['cargo_volume_l']??'—'} لیتر'),
                        Wrap(
                          spacing: 8,
                          children: [
                            if (j['status'] == 'offered')
                              FilledButton(onPressed: () => respondAssignment(j['id'], true), child: Text(driver?['home_branch_id']!=j['dispatch_branch_id']?'تأیید دریافت فراخوان':'پذیرش')),
                            if (j['status'] == 'offered' && driver?['home_branch_id']==j['dispatch_branch_id'])
                              OutlinedButton(onPressed: () => respondAssignment(j['id'], false), child: const Text('رد مأموریت')),
                            if (j['status'] == 'offered' || j['status'] == 'accepted')
                              OutlinedButton(onPressed: () => requestVehicleChange(j), child: const Text('درخواست تغییر وسیله')),
                            if (j['status'] == 'accepted' || j['status'] == 'in_progress')
                              OutlinedButton(onPressed: () => startReturn(j['id']), child: const Text('شروع بازگشت')),
                            if (j['status'] == 'returning')
                              FilledButton(onPressed: () => finishAssignment(j['id']), child: const Text('رسیدم و پایان مأموریت')),
                          ],
                        ),
                      ],
                    ),
                  ),
                  for (final raw in (j['assignment_stops'] as List? ?? []))
                    Builder(
                      builder: (context) {
                        final stop = Map<String, dynamic>.from(raw);
                        final order = stop['orders'] as Map? ?? {};
                        final customer = order['customers'] as Map? ?? {};
                        final allStops = j['assignment_stops'] as List;
                        final delivered = allStops.where((x) => x['status'] == 'delivered').length;
                        return ListTile(
                          title: Text('${stop['stop_order']} از ${allStops.length} — ${customer['full_name'] ?? 'مشتری'}'),
                          subtitle: Text('${delivered} از ${allStops.length} تحویل | ${customer['address'] ?? ''}'),
                          trailing: Row(mainAxisSize:MainAxisSize.min,children:[if(customer['lat']!=null&&customer['lng']!=null)IconButton(tooltip:'مسیریابی نشان',onPressed:()=>openNavigation(customer),icon:const Icon(Icons.navigation)),stop['status'] == 'delivered'?const Icon(Icons.check_circle,color:Colors.green):PopupMenuButton<String>(
                                  onSelected: (value) => updateStop(stop, value),
                                  itemBuilder: (_) => [
                                    if (stop['status'] == 'pending')
                                      const PopupMenuItem(value: 'arrived', child: Text('رسیدم')),
                                    if (stop['status'] == 'arrived')
                                      const PopupMenuItem(value: 'delivered', child: Text('تحویل دادم')),
                                    if (stop['status'] == 'arrived')
                                      const PopupMenuItem(value: 'failed', child: Text('تحویل ناموفق')),
                                  ],
                                )]),
                        );
                      },
                    ),
                ],
              ),
            ),
          if (jobs.isEmpty)
            const Padding(padding: EdgeInsets.all(20), child: Text('مأموریتی ندارید')),
        ],
      ),
    ),
  );
}
}

Future<void> startTracking(String shift,String driver)async{final prefs=await SharedPreferences.getInstance();await prefs.setString('tracking_shift_id',shift);await prefs.setString('tracking_driver_id',driver);const ch=AndroidNotificationChannel('fleet_gps','ردیابی شیفت',description:'موقعیت‌یابی فقط در شیفت فعال',importance:Importance.low);await FlutterLocalNotificationsPlugin().resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()?.createNotificationChannel(ch);final svc=FlutterBackgroundService();await svc.configure(androidConfiguration:AndroidConfiguration(onStart:trackingEntry,autoStart:false,isForegroundMode:true,notificationChannelId:'fleet_gps',initialNotificationTitle:'شیفت فعال',initialNotificationContent:'ثبت موقعیت هنگام شیفت',foregroundServiceNotificationId:411),iosConfiguration:IosConfiguration());await svc.startService();svc.invoke('start',{'shift':shift,'driver':driver});}
@pragma('vm:entry-point')void trackingEntry(ServiceInstance svc)async{DartPluginRegistrant.ensureInitialized();if(url.isEmpty||key.isEmpty)return;try{await Supabase.initialize(url:url,publishableKey:key);}catch(_){ }final prefs=await SharedPreferences.getInstance();String? shift=prefs.getString('tracking_shift_id'),driver=prefs.getString('tracking_driver_id');svc.on('start').listen((e)async{final data=e??<String,dynamic>{};if(data['shift']!=null){shift=data['shift'].toString();await prefs.setString('tracking_shift_id',shift!);}if(data['driver']!=null){driver=data['driver'].toString();await prefs.setString('tracking_driver_id',driver!);}});svc.on('stop').listen((e)async{await prefs.remove('tracking_shift_id');await prefs.remove('tracking_driver_id');svc.stopSelf();});var uploading=false;Timer.periodic(const Duration(seconds:25),(t)async{if(uploading||shift==null||driver==null)return;uploading=true;try{final p=await Geolocator.getCurrentPosition();final queue=prefs.getStringList('gps_queue')??[];queue.add(jsonEncode({'client_ping_id':'${DateTime.now().microsecondsSinceEpoch}-${p.latitude}-${p.longitude}','driver_id':driver,'shift_id':shift,'lat':p.latitude,'lng':p.longitude,'accuracy_m':p.accuracy,'recorded_at':DateTime.now().toUtc().toIso8601String()}));if(queue.length>1000)queue.removeRange(0,queue.length-1000);await prefs.setStringList('gps_queue',queue);final pending=prefs.getStringList('gps_queue')??[];final remaining=<String>[];for(final raw in pending){try{final ping=jsonDecode(raw) as Map<String,dynamic>;await Supabase.instance.client.rpc('driver_ingest_location_ping',params:{'p_client_ping_id':ping['client_ping_id'],'p_shift_id':ping['shift_id'],'p_lat':ping['lat'],'p_lng':ping['lng'],'p_accuracy_m':ping['accuracy_m'],'p_recorded_at':ping['recorded_at']});}catch(_){remaining.add(raw);}}await prefs.setStringList('gps_queue',remaining);}catch(_){ }finally{uploading=false;}});}
