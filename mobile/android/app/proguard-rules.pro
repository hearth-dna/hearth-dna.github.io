# Rules for R8 on top of the default proguard-android-optimize.txt (app/build.gradle.kts).
#
# None are needed to keep the app working: nothing in it is reached by reflection, org.json is the
# platform's own, and AndroidX, Compose and Play services ship their own consumer rules. This file
# only keeps crash reports readable: file names and line numbers survive, and Play maps the
# obfuscated names back with the mapping that `make android-publish` uploads.
-keepattributes SourceFile,LineNumberTable
-renamesourcefileattribute SourceFile
