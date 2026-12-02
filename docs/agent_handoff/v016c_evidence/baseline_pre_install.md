# V016-C 上机实测 · 安装前基线（2026-10-24 11:58:45 +0800）

## 设备
emulator-5554: ro.kernel.qemu=1 ro.hardware=ranchu model=sdk_gphone64_x86_64 sdk=35
emulator-5556: ro.kernel.qemu=1 ro.hardware=ranchu model=sdk_gphone64_x86_64 sdk=35
结论：两台均为 Android 模拟器，非真实手机。

## 已安装 App（安装前）
两台一致：com.peakvision.between_us versionCode=4006 versionName=0.1.6 flags=[DEBUGGABLE] 证书=Android Debug
签名证书 SHA-256 = f444eb93fb0f038bcb3a31970a571b496d329a5d1068a2ed98b2b31750f27eea
App 私有数据目录（需保留）：cover_albums/ cover_uploads/ home_covers/ profileInstalled

## 待安装 APK
路径 build/app/outputs/flutter-apk/app-debug.apk
SHA-256 53b72b31e43a86cf4828c7ece6cca3237bf66245e28df1526522fe697b826f32
大小 218038549 字节
versionCode=4006 versionName=0.1.6（与已装相同 → 覆盖安装，非降级）
签名证书 SHA-256 = f444eb93…（与已装一致 → 无签名冲突）
内嵌后端：kernel_blob.bin 中 3 处 http://10.0.2.2:54321，0 处 supabase.co；无 libapp.so（debug JIT）

## 本地 Docker Supabase 基线计数
auth_users=5 profiles=5 couple_spaces=2 couple_memberships=4 couple_covers=1 cover_photos=1 notes=1 plans=5 anniversaries=4 storage_objects=1

## 现有封面照片明细
                  id                  |           couple_space_id            |                                                    storage_path                                                    | sort_index |             uploaded_by              | deleted_at 
--------------------------------------+--------------------------------------+--------------------------------------------------------------------------------------------------------------------+------------+--------------------------------------+------------
 582ba771-825d-4034-bb17-8512c659c119 | 22b49682-c480-4ce5-95b6-d9ea77d9f128 | 22b49682-c480-4ce5-95b6-d9ea77d9f128/d06d7115-4720-4788-ba7a-df6b3c388c13/88da1b7f-7518-4767-a4d3-4e42c4531d8a.png |          0 | d06d7115-4720-4788-ba7a-df6b3c388c13 | 
(1 row)

## 现有情侣成员
           couple_space_id            |              profile_id              |  role   | status 
--------------------------------------+--------------------------------------+---------+--------
 22b49682-c480-4ce5-95b6-d9ea77d9f128 | d06d7115-4720-4788-ba7a-df6b3c388c13 | owner   | active
 22b49682-c480-4ce5-95b6-d9ea77d9f128 | 7b763d84-9200-48dd-b57d-01f0216855ce | partner | active
 fb1f28bb-d51c-4c1d-99e4-acf42b861dd7 | 76e70b41-7444-4738-abdb-fe04d9c55997 | owner   | active
 fb1f28bb-d51c-4c1d-99e4-acf42b861dd7 | f2ab4a97-0285-4e65-b9f0-29665681c2a7 | partner | active
(4 rows)

## Storage 对象
   bucket_id   |                                                        name                                                        
---------------+--------------------------------------------------------------------------------------------------------------------
 couple-covers | 22b49682-c480-4ce5-95b6-d9ea77d9f128/d06d7115-4720-4788-ba7a-df6b3c388c13/88da1b7f-7518-4767-a4d3-4e42c4531d8a.png
(1 row)

