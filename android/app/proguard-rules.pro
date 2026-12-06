# Room instantiates generated RoomDatabase implementations (such as
# WorkManager's WorkDatabase_Impl) via zero-arg constructor reflection.
-keepclassmembers class * extends androidx.room.RoomDatabase {
    <init>();
}
