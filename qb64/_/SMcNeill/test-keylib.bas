'$Include:'Keyboard Library2.QLB'

Screen _NewImage(800, 600, 32)

' Load a Unicode-capable TrueType font from Windows Fonts
f& = _LoadFont("segoeui.ttf", 24)
If f& > 0 Then _Font f&

Init_KeyCodes "32"

Do
    k& = KeyHit
    If k& > 0 And k& < 15000 Then
        Cls
        u32$ = _MK$(_Unsigned Long, k&)
        _UPrintString (10, 10), "Code: " + Str$(k&) + "  Char: "
        _UPrintString (220, 10), u32$, , 32, f&
        a$ = a$ + u32$
        _UPrintString (10, 50), a$, , 32, f&
    End If
    _Limit 60
Loop Until k& = 27
