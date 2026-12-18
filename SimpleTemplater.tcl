#!/usr/bin/tclsh

# A Simple Template Parser
package provide "SimpleTemplater" 0.1

namespace eval ::SimpleTemplater {

    set debug 0
    set invalidTemplateString ""
    array set customFilter {}
    set functions {
        for
        if
    }

    set functionsWithIndex {
        if
    }

    array set functionOperators {
        for { in }
        if  { in < > <= >= ni == != }
    }

    array set _op {}
    foreach { key val } [array get functionOperators] {
        foreach v $val {
            set _op($v) ""
        }
    }
    set operators [array names _op]
    unset _op key val v

    set additionalAttributes        "loop.count"
    set objectExpression_1          "(\\w+(?:\\.\\d+|\\.\\w+|\\|\\S+)*|[join $additionalAttributes "|"]|\".*\")"
    set functionPattern             "{% *([join $functions "|"]) +(\\w+(?: *, *\\w+)*) +([join $operators "|"]) +$objectExpression_1 *%}"
    set functionPatternWithIndex    "{% *([join $functionsWithIndex "|"]) +$objectExpression_1 +([join $operators "|"]) +$objectExpression_1 *%}"
    set functionPatternTruthCheck   "{% *(if) +(not |!)? *$objectExpression_1 +%}"
    set functionEndPattern          "{% *end([join $functions "|"]) *%}"
    set lappendCmd                  "lappend ::SimpleTemplater::renderedData"

    proc setConfig { args } {
        variable debug
        variable invalidTemplateString

        foreach key [dict keys $args]  {
            switch $key {
                "-debug" {
                    if { [dict get $args $key] == "true" } {
                        set debug 1
                    } elseif { [dict get $args $key] == "false" } {
                        set debug 0
                    }
                }
                "-invalid_template_string" {
                    set invalidTemplateString [dict get $args $key]
                }
                default {}
            }
        }
    }

    proc dquoteEscape { str } {
        return [regsub -all {"} $str {\"}]
    }

    # Template text as the inside of a "..." word of the generated code:
    # every character Tcl would substitute, and the braces (the code of a
    # loop or an if is a braced word), comes out literally
    proc textEscape { str } {
        return [regsub -all {[][${}\\"]} $str {\\&}]
    }

    # A value of the template (a literal, an argument of a filter, a key)
    # as one word of the generated code, taken literally
    proc tclWord { str } {
        if { $str eq "" } { return "{}" }
        regsub -all {[][${}\\"; \t]} $str {\\&} str
        return [string map [list \n {\n} \r {\r}] $str]
    }

    # A string literal "..." or '...' that starts at index start of str.
    # Backslash takes the next character literally. Returns the value and
    # the index of the closing quote, or an error if there is none
    proc scanLiteral { str start } {
        set q [string index $str $start]
        set value ""
        set len [string length $str]
        for { set i [expr {$start + 1}] } { $i < $len } { incr i } {
            set c [string index $str $i]
            if { $c eq "\\" && $i + 1 < $len } {
                append value [string index $str [incr i]]
            } elseif { $c eq $q } {
                return [list $value $i]
            } else {
                append value $c
            }
        }
        return -code error "unterminated string literal in template: $str"
    }

    proc error2Html { str } {
        # regsub -all {(\{|\}|\")} $str {\\\1} str
        regsub -all "\\r\\n" $str "<br/>" str
        regsub -all "\\n" $str "<br/>" str
        regsub -all " " $str "\\&nbsp;" str
        return $str
    }

    proc htmlEscape { str { tick 0 } } {
        regsub -all "&" $str "\\&amp;" str
        regsub -all "\"" $str "\\&quot;" str
        regsub -all "<" $str "\\&lt;" str
        regsub -all ">" $str "\\&gt;" str

        if { $tick } {
            regsub -all "'" $str "\\&#8217;" str
        } else {
            regsub -all "'" $str "\\&#39;" str
        }
        return $str
    }

    proc urlEscape { url } {
        # to be implemented!
    }

    proc escapeJS { url } {
        # to be implemented!
    }

    proc bufferOut { msg } {
        variable _bufferOut

        lappend _bufferOut $msg
    }

    proc executeCommand { cmd } {
        variable debug
        if { $debug } { puts stderr "\[$cmd\]" }
        return "\[$cmd\]"
    }

    proc debugHint { context_var } {
        return [regsub {.*SimpleTemplater::object\((.*)\)} $context_var {\1}]
    }

    proc objectExists { obj_var index { not_loop 0 } } {
        variable invalidTemplateString
        variable invalidTemplateLoopString
        variable debug
        upvar $obj_var object

        set out ""
        set found 0
        if { [info exists object($index)] } {
            set found 1
            set out $object($index)
        } elseif { $not_loop } {
            set out $invalidTemplateString
        } else {
            set out $invalidTemplateLoopString
        }
        if { !$found && $debug } {
            puts stderr "Please check your template var $index"
            # TODO: throw errors
        }
        return $out
    }

    proc listExists { context index { not_loop 0 } } {
        variable invalidTemplateString
        variable invalidTemplateLoopString
        variable debug

        set out ""
        set found 0
        if { $index > -1 && $index < [llength $context] } {
            set found 1
            set out [lindex $context $index]
        } elseif { $not_loop } {
            set out $invalidTemplateString
        } else {
            set out $invalidTemplateLoopString
        }

        if { !$found && $debug } {
            puts stderr "Index ($index) out of range"
            # TODO: throw errors
        }
        return $out
    }

    proc dictExists { context index { not_loop 0 } } {
        variable invalidTemplateString
        variable invalidTemplateLoopString
        variable debug

        set out ""
        set found 0
        if { ![catch { dict exists $context $index } errMsg] && [dict exists $context $index] } {
            set found 1
            set out [dict get $context $index]
        } elseif { $not_loop } {
            set out $invalidTemplateString
        } else {
            set out $invalidTemplateLoopString
        }

        if { !$found && $debug } {
            puts stderr "Key ($index) not found"
            # TODO: throw errors
        }
        return $out
    }

    proc staticData { data } {
        return "{$data}"
    }

    proc registerFilter { args } {
        variable customFilter

        set name [dict get $args "-filter"]
        set proc [dict get $args "-proc"]
        set customFilter($name) $proc
        set customFilter($name,html_escape) 1
        set customFilter($name,tick) 0

        if { [dict exists $args "-safe"] } {
            if { [dict get $args "-safe"] == "true" } {
                set customFilter($name,html_escape) 0
            } elseif { [dict get $args "-safe"] == "false" } {
                set customFilter($name,html_escape) 1
            }
        }

        if { [dict exists $args "-tick"] } {
            if { [dict get $args "-tick"] == "true" } {
                set customFilter($name,tick) 1
            } elseif { [dict get $args "-tick"] == "false" } {
                set customFilter($name,tick) 0
            }
        }
    }

    proc applyFilters { object filter html_escape_var tick_var } {
        upvar $html_escape_var html_escape
        upvar $tick_var tick

        switch $filter {
            safe {
                set html_escape 0
            }
            tick {
                set tick 1
            }
            urlescape {
                # to be implemented!
                # set object "\[urlEscape $object\]"
            }
            escapejs {
                # to be implemented!
                # set object "\[escapeJS $object\]"
            }
            default {}
        }
        return $object
    }

    proc processObject { object { not_loop 0 } } {
        variable debug
        variable customFilter
        variable additionalAttributes

        set htmlEscape 0
        set tick 0
        if { $not_loop } {
            set htmlEscape 1
        }

        set object [string trim $object]
        if { [string index $object 0] in {\" '} } {
            # a string literal, maybe with filters: {{"css/app.css"|asset}}
            lassign [scanLiteral $object 0] literal end
            set rest [string trim [string range $object [expr {$end + 1}] end]]
            if { $rest ne "" && [string index $rest 0] ne "|" } {
                return -code error "unexpected '$rest' after string literal in template"
            }
            set transformFuncs [lrange [split $rest "|"] 1 end]
            if { $debug } { puts stderr "literal : '$literal' transform functions: '$transformFuncs'" }
            set newObj [tclWord $literal]
        } else {
            lappend objSplit {*}[split $object "|"]
            set object [string trim [lindex $objSplit 0]]
            set transformFuncs [lrange $objSplit 1 end]
            if { $debug } { puts stderr "object : '$object' transform functions: '$transformFuncs'" }
            set objSplit ""
            lappend objSplit {*}[split $object "."]
            set mainObj [lindex $objSplit 0]
            set rest [lrange $objSplit 1 end]
            if { $object in $additionalAttributes } {
                set newObj "\[::SimpleTemplater::objectExists ::SimpleTemplater::object [tclWord $object] $not_loop\]"
            } else {
                set newObj "\[::SimpleTemplater::objectExists ::SimpleTemplater::object [tclWord $mainObj] $not_loop\]"
                foreach index $rest {
                    if { [regexp "^\\d+$" $index] } {
                        set newObj "\[::SimpleTemplater::listExists $newObj $index $not_loop\]"
                    } elseif { [regexp "^\\w+$" $index]} {
                        set newObj "\[::SimpleTemplater::dictExists $newObj $index $not_loop\]"
                    }
                }
            }
        }

        foreach _filter $transformFuncs {
            # the arguments are after the first ':' (they can have others)
            set _args ""
            if { [set colon [string first ":" $_filter]] >= 0 } {
                set _args [string range $_filter [expr {$colon + 1}] end]
                set _filter [string range $_filter 0 [expr {$colon - 1}]]
            }
            set filter $_filter
            set filter [string trim $filter]
            set args ""
            set _args [string trim [string trim $_args] "\""]
            foreach  arg [split $_args ,] {
                append args " " [tclWord [string trim $arg]]
            }
            set args [string trim $args]
            if { $debug } { puts stderr "filter : $filter args : $args" }
            if [info exists customFilter($filter)] {
                if { $args != "" } {
                    set newObj "\[$customFilter($filter) $newObj $args\]"
                } else {
                    set newObj "\[$customFilter($filter) $newObj\]"
                }
                if { !$customFilter($filter,html_escape) } {
                    set htmlEscape 0
                }
                if { $customFilter($filter,tick) } {
                    set tick 1
                }
                continue
            }
            if { $debug } { puts stderr "No customFilter '$filter' found, looking inbuilt filters" }
            set newObj [applyFilters $newObj $filter htmlEscape tick]
        }

        if { $htmlEscape } {
            return "\[::SimpleTemplater::htmlEscape $newObj $tick\]"
        }
        if { $debug } { puts stderr "final object : '$newObj'" }
        return $newObj
    }

    proc getContext { str } {
        return [subst [processObject $str]]
    }

    proc processFunc_for { params } {
        variable functionOperators
        variable debug

        set function    [lindex $params 0]
        set iter        [lindex $params 1]
        set operator    [lindex $params 2]
        set limiter     [lindex $params 3]

        if { $operator ni $functionOperators($function) } { error "Unsupported operator '$operator' used!" }
        foreach it [split $iter ,] {
            set it [string trim $it]
            lappend newIter ::SimpleTemplater::object($it)
        }
        if { [regexp "^\"(.*)\"$" $limiter --> newLimiter] } {
            if { $debug } { puts stderr "Static limiter: '$limiter'"}
            regsub -all {([][$\\])} $newLimiter {\\\1} newLimiter ;# disable command executions
            set limiter [staticData $newLimiter]
        } else {
            if { $debug } { puts stderr "Dynamic limiter: '$limiter'"}
            set limiter [processObject $limiter]
        }
        return "foreach \{ $newIter \} $limiter \{"
    }

    proc processFunc_if { params } {
        variable functionOperators
        variable debug

        set function    [lindex $params 0]
        set iter        [lindex $params 1]
        set operator    [lindex $params 2]
        set limiter     [lindex $params 3]

        if { $operator ni $functionOperators($function) } { error "Unsupported operator '$operator' used!" }
        if { [regexp "^\"(.*)\"$" $limiter --> newLimiter] } {
            if { $debug } { puts stderr "Static limiter: '$limiter'"}
            regsub -all {([][$\\])} $newLimiter {\\\1} newLimiter ;# disable command executions
            set limiter [staticData $newLimiter]
        } else {
            if { $debug } { puts stderr "Dynamic limiter: '$limiter'"}
            set limiter [processObject $limiter]
        }
        if { [regexp "^\"(.*)\"$" $iter --> newIter] } {
            if { $debug } { puts stderr "Static iter: '$iter'"}
            regsub -all {([][$\\])} $newIter {\\\1} newIter ;# disable command executions
            set iter [staticData {*}$newIter]
        } else {
            if { $debug } { puts stderr "Dynamic iter: '$iter'"}
            set iter [processObject $iter]
        }
        return "if \{ $iter $operator $limiter \} \{"
    }

    proc processFuncWithIndex_if { params } {
        processFunc_if $params
    }

    proc processFuncTruthiness_if { params } {
        variable functionOperators
        variable debug

        set function    [lindex $params 0]
        set operator    [lindex $params 1]
        set var         [lindex $params 2]

        if { [regexp "^\"(.*)\"$" $var --> newVar] } {
            if { $debug } { puts stderr "Static variable: '$var'"}
            regsub -all {([][$\\])} $newVar {\\\1} newVar ;# disable command executions
            set var [staticData {*}$newVar]
        } else {
            if { $debug } { puts stderr "Dynamic variable: '$var'"}
            set var [processObject $var]
        }

        if { $operator ne "" } { set operator "!" }
        return "if \{ ${operator}(($var ne \"\") && ($var != 0)) \} \{"
    }

    # A piece of template text, with its {{ }} expressions, as the inside
    # of a "..." word of the generated code. The text is never evaluated.
    proc processLine { line } {
        set out ""
        set pos 0
        while { [set s [string first "\{\{" $line $pos]] >= 0 } {
            # the expression ends at the first closing pair not in a literal
            set i [expr {$s + 2}]
            while { [string index $line $i] in {" " "\t"} } { incr i }
            if { [string index $line $i] in {\" '} &&
                 ![catch { scanLiteral $line $i } lit] } {
                set i [expr {[lindex $lit 1] + 1}]
            }
            set e [string first "\}\}" $line $i]
            if { $e < 0 } { break }
            append out [textEscape [string range $line $pos [expr {$s - 1}]]] \
                [processObject [string range $line [expr {$s + 2}] [expr {$e - 1}]] 1]
            set pos [expr {$e + 2}]
        }
        append out [textEscape [string range $line $pos end]]
        return $out
    }

    # Is tag (the whole {% ... %}) a block tag of the parser?
    proc isBlockTag { tag } {
        variable functionPattern
        variable functionPatternWithIndex
        variable functionPatternTruthCheck
        variable functionEndPattern
        foreach re [list $functionPattern $functionPatternWithIndex \
                        $functionPatternTruthCheck {{% *else *%}} $functionEndPattern] {
            if { [regexp "^$re\$" $tag] } { return 1 }
        }
        return 0
    }

    # A line as a list of {text string} and {tag string}, the tags being
    # the block tags in it; other {% %} stay in the text
    proc splitLine { line } {
        set tokens ""
        set text ""
        set pos 0
        while { [set s [string first "\{%" $line $pos]] >= 0 } {
            set e [string first "%\}" $line [expr {$s + 2}]]
            if { $e < 0 } { break }
            set tag [string range $line $s [expr {$e + 1}]]
            if { [isBlockTag $tag] } {
                append text [string range $line $pos [expr {$s - 1}]]
                if { $text ne "" } { lappend tokens text $text }
                lappend tokens tag $tag
                set text ""
            } else {
                append text [string range $line $pos [expr {$e + 1}]]
            }
            set pos [expr {$e + 2}]
        }
        append text [string range $line $pos end]
        if { $text ne "" } { lappend tokens text $text }
        return $tokens
    }

    # Append to the line being rendered (the last one), for the text that
    # follows a block tag in the same line of the template
    proc appendOut { str } {
        variable renderedData
        if { [llength $renderedData] } {
            lset renderedData end [lindex $renderedData end]$str
        } else {
            lappend renderedData $str
        }
    }

    # The code of a block tag. indent is cosmetic (the generated code).
    proc emitTag { tag indent } {
        variable debug
        variable functionPattern
        variable functionEndPattern
        variable functionPatternWithIndex
        variable functionPatternTruthCheck
        variable lappendCmd
        variable callStack

        set loop_enabled {
            for
        }
        set indent "${indent}[string repeat " " [string length $lappendCmd]]"

        if { [regexp "^$functionPattern\$" $tag --> function iter operator limiter] } {
            if { $debug } { puts stderr "function:$function iter:$iter operator:$operator limiter:$limiter" }
            lappend callStack $function
            set params [list $function $iter $operator $limiter]
            if { $function in $loop_enabled } {
                bufferOut "${indent}set ::SimpleTemplater::loop(last_loop) \[incr ::SimpleTemplater::loopCnt\]"
                bufferOut "${indent}set ::SimpleTemplater::loop(\$::SimpleTemplater::loop(last_loop)) 0"
                bufferOut "${indent}set ::SimpleTemplater::object(loop.count) \$::SimpleTemplater::loop(\$::SimpleTemplater::loop(last_loop))"
            }
            bufferOut "${indent}[processFunc_${function} $params]"
            if { $function in $loop_enabled } {
                bufferOut "[string repeat " " 4]${indent}incr ::SimpleTemplater::loop(\$::SimpleTemplater::loop(last_loop))"
                bufferOut "[string repeat " " 4]${indent}set ::SimpleTemplater::object(loop.count) \$::SimpleTemplater::loop(\$::SimpleTemplater::loop(last_loop))"
            }
        } elseif { [regexp "^$functionPatternWithIndex\$" $tag --> function iter operator limiter] } {
            if { $debug } { puts stderr "function:$function iter:$iter operator:$operator limiter:$limiter" }
            lappend callStack $function
            set params [list $function $iter $operator $limiter]
            bufferOut "${indent}[processFuncWithIndex_${function} $params]"
        } elseif { [regexp "^$functionPatternTruthCheck\$" $tag --> function operator var] } {
            if { $debug } { puts stderr "function:$function operator: $operator variable:$var" }
            lappend callStack $function
            set params [list $function $operator $var]
            bufferOut "${indent}[processFuncTruthiness_${function} $params]"
        } elseif { [regexp {^{% *else *%}$} $tag] } {
            if { [lindex $callStack end] ne "if" } {
                return -code error "else without if in template"
            }
            bufferOut "${indent}\} else \{"
        } elseif { [regexp "^$functionEndPattern\$" $tag --> function_close] } {
            set function [lindex $callStack end]
            if { $function ne $function_close } {
                return -code error "end$function_close without $function_close in template"
            }
            set callStack [lrange $callStack 0 end-1]
            bufferOut " ${indent}\}"
            if { $function in $loop_enabled } {
                bufferOut "${indent}set ::SimpleTemplater::loop(last_loop) \[incr ::SimpleTemplater::loopCnt -1\]"
                bufferOut "${indent}set ::SimpleTemplater::object(loop.count) \$::SimpleTemplater::loop(\$::SimpleTemplater::loop(last_loop))"
            }
        } else {
            return -code error "unknown block tag $tag"
        }
    }

    proc codeGenerator { code } {
        set fh [open generated_code.tcl w]
        puts $fh "#!/usr/bin/tclsh"
        puts $fh "namespace eval ::SimpleTemplater {}"
        puts $fh "array set ::SimpleTemplater::object {\n    [array get ::SimpleTemplater::object]\n}\n"
        puts $fh "$code"
        close $fh
    }

    # The code of a template (a list of lines). Each line of the template
    # is a line of the output, but a line with only a block tag (and
    # spaces) leaves none. Block tags can also be anywhere in a line, with
    # text, expressions and other tags.
    proc parser { template_var } {
        upvar $template_var template

        variable lappendCmd
        variable _bufferOut
        variable callStack ""

        foreach line $template {
            set tokens [splitLine $line]
            set tags [llength [lsearch -all -exact $tokens tag]]

            if { $tags == 0 } {
                bufferOut "$lappendCmd \"[processLine $line]\""
                continue
            }

            # a block tag alone in its line
            if { $tags == 1 } {
                set texts [lmap { type str } $tokens {
                    if { $type ne "text" } continue
                    set str
                }]
                if { [string trim [join $texts ""]] eq "" } {
                    set indent ""
                    if { [lindex $tokens 0] eq "text" } { set indent [lindex $tokens 1] }
                    emitTag [lindex $tokens [expr {[lsearch -exact $tokens tag] + 1}]] $indent
                    continue
                }
            }

            # block tags in a line: it starts a line of the output, which
            # the text after each tag goes on
            set started 0
            foreach { type str } $tokens {
                if { $type eq "text" } {
                    if { $started } {
                        bufferOut "::SimpleTemplater::appendOut \"[processLine $str]\""
                    } else {
                        bufferOut "$lappendCmd \"[processLine $str]\""
                    }
                } else {
                    if { !$started } { bufferOut "$lappendCmd {}" }
                    emitTag $str ""
                }
                set started 1
            }
        }

        if { [llength $callStack] } {
            return -code error "missing end[lindex $callStack end] in template"
        }

        return [join $_bufferOut \n]
    }

    proc flushRenderedData {} {
        variable renderedData

        set output $renderedData
        unset renderedData
        return [join $output "\n"]
    }

    proc readTemplate { template_file } {
        variable readFiles
        if { [info exists readFiles] } {
            dict set readFiles [file normalize $template_file] [file mtime $template_file]
        }
        set template ""
        set error 0
        set fh [open $template_file r]
        fconfigure $fh -encoding utf-8

        if { [catch {
            while { ![eof $fh] } {
                lappend template [gets $fh]
            }
        } errMsg] } {
            set errorinfo $::errorInfo
            set error 1
        }

        close $fh

        if { $error } { return -code "error" -errorinfo "file read error:\n$errorinfo" $errMsg }
        return $template
    }

    proc loadData { obj_var } {
        variable object
        upvar $obj_var obj

        array set object $obj
    }

    proc init {} {
        variable object
        variable loop
        variable renderedData ""
        variable loopCnt 0
        variable _bufferOut ""
        variable invalidTemplateLoopString ""

        array unset loop
        array set loop [list \
            last_loop 0 \
            0 0 \
        ]
        array unset object
        array set object [list]
    }

    # Resolve {% extends %} and {% include %} of a template (a list of
    # lines, in the variable named template): the result, also a list of
    # lines, has the blocks of the template in the layout. A block the
    # template does not define keeps the content it has in the layout.
    # Layouts can extend other layouts. Paths are relative to the
    # directory of the file that names them, with or without quotes.
    # Blocks cannot be nested.
    # @param dir directory of the template
    # @param template name of the variable with the lines of the template
    proc templateExtends { dir template } {
        upvar $template contents
        set src [resolveTemplate $dir [join $contents \n]]
        set contents [clearEmptyLines [split $src \n]]
    }

    variable extendsRegex {\{%\s*?extends\s+?["']?([^"'\s%]+?)["']?\s*?%\}}
    variable includeRegex {\{%\s*?include\s+?["']?([^"'\s%]+?)["']?\s*?%\}}
    variable blockRegex {\{%\s*?block\s+?(\w+?)\s*?%\}(.*?)\{%\s*?endblock\s*?%\}}

    proc resolveTemplate { dir src { depth 0 } } {
        variable extendsRegex
        variable blockRegex

        if { $depth > 20 } {
            return -code error "too many levels of extends"
        }

        set src [applyIncludes $dir $src]

        if { ![regexp $extendsRegex $src -> tplName] } {
            return $src
        }

        set layoutFile [file join $dir $tplName]
        if { ![file isfile $layoutFile] } {
            return -code error "extends $tplName not found at $dir"
        }

        set blocks [dict create]
        foreach { _ name body } [regexp -all -inline $blockRegex $src] {
            dict set blocks $name $body
        }

        set layout [join [readTemplate $layoutFile] \n]
        # a layout that extends another keeps its blocks, to be replaced there
        set keepBlocks [regexp $extendsRegex $layout]
        set out ""
        while { [regexp -indices $blockRegex $layout all nameIdx bodyIdx] } {
            lassign $all s e
            append out [string range $layout 0 [expr {$s - 1}]]
            set name [string range $layout {*}$nameIdx]
            if { [dict exists $blocks $name] } {
                set body [dict get $blocks $name]
                dict unset blocks $name
            } else {
                set body [string range $layout {*}$bodyIdx]
            }
            if { $keepBlocks } {
                append out "{% block $name %}$body{% endblock %}"
            } else {
                append out $body
            }
            set layout [string range $layout [expr {$e + 1}] end]
        }
        append out $layout
        if { $keepBlocks } {
            # blocks this layout does not have go on to the one it extends
            dict for { name body } $blocks {
                append out "{% block $name %}$body{% endblock %}"
            }
        }

        resolveTemplate [file dirname $layoutFile] $out [expr {$depth + 1}]
    }

    # Replace each {% include file %} with the contents of the file,
    # whose own includes are relative to its directory
    proc applyIncludes { dir src { depth 0 } } {
        variable includeRegex

        if { $depth > 20 } {
            return -code error "too many levels of include"
        }

        set out ""
        while { [regexp -indices $includeRegex $src all nameIdx] } {
            lassign $all s e
            append out [string range $src 0 [expr {$s - 1}]]
            set name [string range $src {*}$nameIdx]
            set f [file join $dir $name]
            if { ![file isfile $f] } {
                return -code error "include file $name not found at $dir"
            }
            append out [applyIncludes [file dirname $f] [join [readTemplate $f] \n] [expr {$depth + 1}]]
            set src [string range $src [expr {$e + 1}] end]
        }
        append out $src
    }

    proc clearEmptyLines {buff} {
	lsearch -all -inline -not -exact $buff {}    
    }

    # Compiled templates: each one is a proc, which Tcl compiles to bytecode
    # once. A file template is compiled again when it, or a template it
    # extends or includes, changes (its mtime).
    #   fileCache: normalized path -> {proc {file mtime ...}}
    #   stringCache: template text -> proc (at most maxStrings)
    namespace eval compiled {}
    variable fileCache [dict create]
    variable stringCache [dict create]
    variable maxStrings 500
    variable procCnt 0

    proc CodeProc { code } {
        variable procCnt
        variable debug
        if { $debug } {
            puts stderr $code
            codeGenerator $code
        }
        set name ::SimpleTemplater::compiled::t[incr procCnt]
        proc $name {} $code
        return $name
    }

    proc Fresh { deps } {
        dict for { f mtime } $deps {
            if { [catch {file mtime $f} m] || $m != $mtime } {
                return 0
            }
        }
        return 1
    }

    proc FileProc { template } {
        variable fileCache
        variable readFiles

        set key [file normalize $template]
        if { [dict exists $fileCache $key] } {
            lassign [dict get $fileCache $key] name deps
            if { [Fresh $deps] } {
                return $name
            }
            rename $name {}
            dict unset fileCache $key
        }
        set readFiles [dict create]
        try {
            set contents [readTemplate $template]
            templateExtends [file dirname $template] contents
            init
            set name [CodeProc [parser contents]]
            dict set fileCache $key [list $name $readFiles]
        } finally {
            unset readFiles
        }
        return $name
    }

    proc StringProc { str } {
        variable stringCache
        variable maxStrings

        if { [dict exists $stringCache $str] } {
            return [dict get $stringCache $str]
        }
        set template [split [string map [list \r\n \n] $str] \n]
        init
        set name [CodeProc [parser template]]
        if { [dict size $stringCache] >= $maxStrings } {
            # the oldest goes
            set old [lindex [dict keys $stringCache] 0]
            rename [dict get $stringCache $old] {}
            dict unset stringCache $old
        }
        dict set stringCache $str $name
        return $name
    }

    # Forget the compiled templates
    proc clearCache {} {
        variable fileCache
        variable stringCache
        foreach name [concat [lmap {k v} $fileCache {lindex $v 0}] [dict values $stringCache]] {
            catch {rename $name {}}
        }
        set fileCache [dict create]
        set stringCache [dict create]
    }

    proc Run { name obj } {
        variable object
        init
        loadData obj
        try {
            $name
        } on error {err opts} {
            catch {unset object}
            catch {flushRenderedData}
            return -options $opts $err
        }
        unset object
        return [flushRenderedData]
    }

    proc render { template obj } {
	if {![file exists $template]} {
	    return -code error "template $template not found"
	}
        Run [FileProc $template] $obj
    }

    proc renderString { str obj } {
        Run [StringProc $str] $obj
    }

    proc compile { template } {
        variable compileCnt

        set ns "st[incr compileCnt]_[clock milliseconds]"
        set template [readTemplate $template]

        init

        namespace eval ::${ns} {
            namespace export execute destroy
            namespace ensemble create
        }

        set ::${ns}::code [parser template]

        proc ::${ns}::execute { data } {
            ::SimpleTemplater::init
            ::SimpleTemplater::loadData data
            eval [set [namespace current]::code]
            unset ::SimpleTemplater::object
            return [::SimpleTemplater::flushRenderedData]
        }

        proc ::${ns}::destroy {} {
            namespace delete [namespace current]
        }

        return $ns
    }

}
