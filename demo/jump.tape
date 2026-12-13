Output jump.gif

Source demo/settings.tape

Type "nvim -i NONE -u demo/init.lua -O demo/sample.txt demo/itinerary.txt"
Enter
Sleep 1s

# @keys-on
Type ":GodaMigemoJump"
Enter
Sleep 1.5s
# @keys-clear
Type "toukyou"
Sleep 2.5s
# 左のウィンドウから右の「東京スカイツリー」へ移動する。
# @keys-clear
Type "L"
Sleep 2.5s

# @keys-off
Type ":qa!"
Enter
Sleep 3.5s
