# Release builds only (Flutter's Gradle plugin picks this file up by itself).
#
# The AdMob SDK brings in WorkManager 2.7 and Room 2.2. Both create these classes by reflection, but their own
# rules keep only the class names, so R8 removed the constructors and the release app crashed at launch
# ("Failed to create an instance of androidx.work.impl.WorkDatabase").
-keep class * extends androidx.room.RoomDatabase { <init>(); }
-keep class * extends androidx.work.InputMerger { <init>(); }
