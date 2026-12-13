Output search.gif

Source demo/settings.tape

Type "nvim -i NONE -u demo/init.lua demo/sample.txt"
Enter
Sleep 1s

# @keys-on
Type "/toukyou"
Sleep 700ms
Enter
Sleep 2.5s
# @keys-clear
Type "n"
Sleep 2.5s

# @keys-clear
Type "?toukyou"
Sleep 700ms
Enter
Sleep 2.5s
# @keys-clear
Type "N"
Sleep 2.5s

# @keys-off
Type ":qa!"
Enter
Sleep 3.5s
