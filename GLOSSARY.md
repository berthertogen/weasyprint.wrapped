# Weasyprint.Wrapped

A .NET library that turns HTML into PDF by running a WeasyPrint CLI it carries with it, so consumers install nothing else.

## Language

**Failed print**:
A print for which WeasyPrint reports failure and delivers no usable PDF. A PDF that lacks a stylesheet or image is not a failed print, whatever WeasyPrint wrote about it.
_Avoid_: Print with errors, broken print

**Message**:
Anything WeasyPrint reports about a print, whatever severity it gives it. A print can have messages without being a **failed print**, and can fail without any.
_Avoid_: Warning, error output
