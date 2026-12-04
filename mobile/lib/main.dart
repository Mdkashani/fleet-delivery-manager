import 'dart:async';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:geolocator/geolocator.dart';
import 'package:flutter_background_service/flutter_background_service.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

const url=String.fromEnvironment('SUPABASE_URL');
const key=String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');
const storeLatValue=String.fromEnvironment('STORE_LAT',defaultValue:'0');
final storeLat=double.tryParse(storeLatValue)??0;
const storeLngValue=String.fromEnvironment('STORE_LNG',defaultValue:'0');
final storeLng=double.tryParse(storeLngValue)??0;
Future<void> main() async { WidgetsFlutterBinding.ensureInitialized(); if(url.isNotEmpty&&key.isNotEmpty) await Supabase.initialize(url:url,publishableKey:key); runApp(const App()); }
class App extends StatelessWidget { const App({super.key}); @override Widget build(BuildContext c)=>MaterialApp(title:'محمد ششم، پیک',debugShowCheckedModeBanner:false,theme:ThemeData(colorScheme:ColorScheme.fromSeed(seedColor:const Color(0xff079b8e),brightness:Brightness.light),useMaterial3:true,scaffoldBackgroundColor:const Color(0xfff3f7f8),appBarTheme:const AppBarTheme(backgroundColor:Color(0xff132b3a),foregroundColor:Colors.white,elevation:0,centerTitle:false),cardTheme:CardThemeData(color:Colors.white,elevation:0,margin:const EdgeInsets.only(bottom:12),shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(18),side:const BorderSide(color:Color(0xffe4ebef)))),inputDecorationTheme:InputDecorationTheme(filled:true,fillColor:const Color(0xfff8fbfb),border:OutlineInputBorder(borderRadius:BorderRadius.circular(12),borderSide:const BorderSide(color:Color(0xffdce5e8))),enabledBorder:OutlineInputBorder(borderRadius:BorderRadius.circular(12),borderSide:const BorderSide(color:Color(0xffdce5e8)))),filledButtonTheme:FilledButtonThemeData(style:FilledButton.styleFrom(backgroundColor:const Color(0xff132b3a),foregroundColor:Colors.white,padding:const EdgeInsets.symmetric(horizontal:18,vertical:14),shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(12))))),home:url.isEmpty?const Scaffold(body:Center(child:Text('تنظیم اتصال سرور لازم است'))):const Gate()); }
class Gate extends StatelessWidget { const Gate({super.key}); @override Widget build(BuildContext c)=>StreamBuilder<AuthState>(stream:Supabase.instance.client.auth.onAuthStateChange,builder:(c,s)=>Supabase.instance.client.auth.currentSession==null?const Login():const Home()); }
class Login extends StatefulWidget { const Login({super.key}); @override State<Login> createState()=>_LoginState(); }
class _LoginState extends State<Login>{final e=TextEditingController(),p=TextEditingController();String err='';bool busy=false;Future<void> go()async{setState(()=>busy=true);try{await Supabase.instance.client.auth.signInWithPassword(email:e.text.trim(),password:p.text);}catch(x){setState(()=>err=x.toString());}finally{if(mounted)setState(()=>busy=false);}}@override Widget build(BuildContext c)=>Scaffold(body:Center(child:ConstrainedBox(constraints:const BoxConstraints(maxWidth:420),child:Padding(padding:const EdgeInsets.all(24),child:Column(mainAxisSize:MainAxisSize.min,children:[Container(width:76,height:76,decoration:BoxDecoration(color:const Color(0xff132b3a),borderRadius:BorderRadius.circular(24)),child:const Icon(Icons.route_rounded,size:42,color:Color(0xff35d4b8))),const SizedBox(height:14),const Text('محمد ششم، پیک',style:TextStyle(fontSize:24)),TextField(controller:e,decoration:const InputDecoration(labelText:'ایمیل')),TextField(controller:p,obscureText:true,decoration:const InputDecoration(labelText:'رمز عبور')),Text(err,style:const TextStyle(color:Colors.red)),FilledButton(onPressed:busy?null:go,child:Text(busy?'در حال ورود':'ورود'))])))));}
class Home extends StatefulWidget{const Home({super.key});@override State<Home> createState()=>_HomeState();}
class _HomeState extends State<Home>{final db=Supabase.instance.client;Map<String,dynamic>? driver,activeShift;List<Map<String,dynamic>> jobs=[];bool shift=false,loading=true;String msg='';@override void initState(){super.initState();load();}Future<Position> gps()async{if(!await Geolocator.isLocationServiceEnabled())throw Exception('GPS خاموش است');var p=await Geolocator.checkPermission();if(p==LocationPermission.denied)p=await Geolocator.requestPermission();if(p==LocationPermission.denied||p==LocationPermission.deniedForever)throw Exception('مجوز GPS لازم است');return Geolocator.getCurrentPosition();}
Future<void> load()async{try{final u=db.auth.currentUser!;final d=await db.from('drivers').select().eq('user_id',u.id).maybeSingle();if(d==null){setState(()=>msg='پرونده پیک به حساب ورود متصل نیست.');return;}final s=await db.from('shifts').select().eq('driver_id',d['id']).eq('status','active').maybeSingle();final a=await db.from('assignments').select('id,status,assignment_stops(id,stop_order,status,orders(order_number,package_count,customers(full_name,address)))').eq('driver_id',d['id']).inFilter('status',['offered','accepted','in_progress','returning']);setState(() { driver=d; activeShift=s; shift=s!=null; jobs=List<Map<String,dynamic>>.from(a); loading=false; });}catch(x){setState(() { msg=x.toString(); loading=false; });}}
Future<void> checkin()async{try{final p=await gps();if(storeLat!=0&&Geolocator.distanceBetween(p.latitude,p.longitude,storeLat,storeLng)>180)throw Exception('خارج از محدوده فروشگاه هستید');final shiftId=await db.rpc('driver_start_shift',params:{'p_lat':p.latitude,'p_lng':p.longitude});await startTracking(shiftId.toString(),driver!['id']);await load();}catch(x){setState(()=>msg=x.toString());}}
Future<void> stopShift()async{try{final p=await gps();if(activeShift==null)throw Exception('شیفت فعالی پیدا نشد');await db.rpc('driver_finish_shift',params:{'p_shift_id':activeShift!['id'],'p_lat':p.latitude,'p_lng':p.longitude});FlutterBackgroundService().invoke('stop');await load();}catch(x){setState(()=>msg=x.toString());}}
Future<void> updateStop(Map s,String status)async{try{Position? p;if(status=='delivered')p=await gps();String? reason;if(status=='failed'){final c=TextEditingController();reason=await showDialog<String>(context:context,builder:(ctx)=>AlertDialog(title:const Text('علت عدم تحویل'),content:TextField(controller:c,maxLines:3,decoration:const InputDecoration(hintText:'علت را وارد کنید')),actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('انصراف')),FilledButton(onPressed:()=>Navigator.pop(ctx,c.text.trim()),child:const Text('ثبت'))]));if(reason==null)return;if(reason.isEmpty)throw Exception('ثبت علت عدم تحویل الزامی است');}await db.rpc('driver_update_stop',params:{'p_stop_id':s['id'],'p_status':status,'p_reason':reason,'p_driver_note':null,'p_lat':p?.latitude,'p_lng':p?.longitude});await load();}catch(x){setState(()=>msg=x.toString());}}
Future<void> respondAssignment(String id,bool accept)async{try{String? reason;if(!accept){final c=TextEditingController();reason=await showDialog<String>(context:context,builder:(ctx)=>AlertDialog(title:const Text('علت رد مأموریت'),content:TextField(controller:c,decoration:const InputDecoration(hintText:'علت را وارد کنید')),actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('انصراف')),FilledButton(onPressed:()=>Navigator.pop(ctx,c.text.trim()),child:const Text('ثبت'))]));if(reason==null)return;if(reason!.isEmpty)throw Exception('ثبت علت رد الزامی است');}await db.rpc('driver_respond_assignment',params:{'p_assignment_id':id,'p_accept':accept,'p_reason':reason});await load();}catch(x){setState(()=>msg=x.toString());}}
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
                colors: [Color(0xff132b3a), Color(0xff20505b)],
                begin: Alignment.topRight,
                end: Alignment.bottomLeft,
              ),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('پنل اختصاصی پیک', style: TextStyle(color: Color(0xff9edbd0), fontSize: 12)),
                const SizedBox(height: 8),
                Text(driver?['full_name']?.toString() ?? 'پیک',
                    style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.bold)),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Icon(shift ? Icons.radio_button_checked : Icons.radio_button_unchecked,
                        color: shift ? const Color(0xff5ce0bd) : Colors.white70, size: 16),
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
          if (msg.isNotEmpty) Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text(msg, style: const TextStyle(color: Colors.red)),
          ),
          const Text('مأموریت‌های من', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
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
                        Wrap(
                          spacing: 8,
                          children: [
                            if (j['status'] == 'offered')
                              FilledButton(onPressed: () => respondAssignment(j['id'], true), child: const Text('پذیرش')),
                            if (j['status'] == 'offered')
                              OutlinedButton(onPressed: () => respondAssignment(j['id'], false), child: const Text('رد مأموریت')),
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
                          trailing: stop['status'] == 'delivered'
                              ? const Icon(Icons.check_circle, color: Colors.green)
                              : PopupMenuButton<String>(
                                  onSelected: (value) => updateStop(stop, value),
                                  itemBuilder: (_) => [
                                    if (stop['status'] == 'pending')
                                      const PopupMenuItem(value: 'arrived', child: Text('رسیدم')),
                                    if (stop['status'] == 'arrived')
                                      const PopupMenuItem(value: 'delivered', child: Text('تحویل دادم')),
                                    if (stop['status'] == 'arrived')
                                      const PopupMenuItem(value: 'failed', child: Text('تحویل ناموفق')),
                                  ],
                                ),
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

Future<void> startTracking(String shift,String driver)async{const ch=AndroidNotificationChannel('fleet_gps','ردیابی شیفت',description:'موقعیت‌یابی فقط در شیفت فعال',importance:Importance.low);await FlutterLocalNotificationsPlugin().resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()?.createNotificationChannel(ch);final svc=FlutterBackgroundService();await svc.configure(androidConfiguration:AndroidConfiguration(onStart:trackingEntry,autoStart:false,isForegroundMode:true,notificationChannelId:'fleet_gps',initialNotificationTitle:'شیفت فعال',initialNotificationContent:'ثبت موقعیت هنگام شیفت',foregroundServiceNotificationId:411),iosConfiguration:IosConfiguration());await svc.startService();svc.invoke('start',{'shift':shift,'driver':driver});}
@pragma('vm:entry-point')void trackingEntry(ServiceInstance svc)async{DartPluginRegistrant.ensureInitialized();if(url.isEmpty||key.isEmpty)return;try{await Supabase.initialize(url:url,publishableKey:key);}catch(_){ }String? shift,driver;svc.on('start').listen((e){shift=e?['shift'];driver=e?['driver'];});svc.on('stop').listen((e)=>svc.stopSelf());Timer.periodic(const Duration(seconds:25),(t)async{if(shift==null||driver==null)return;try{final p=await Geolocator.getCurrentPosition();await Supabase.instance.client.from('location_pings').insert({'driver_id':driver,'shift_id':shift,'lat':p.latitude,'lng':p.longitude,'accuracy_m':p.accuracy,'recorded_at':DateTime.now().toUtc().toIso8601String()});}catch(_){}});}
