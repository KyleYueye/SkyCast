%option noyywrap yylineno noinput nounput
%x COMMENT LONG
%{
#include "parser.h"
static int eqs, iscomment;
%}
%%
[ \r\t\f\v\n]+ ;
"--" { BEGIN(COMMENT); }
<COMMENT>\[=*\[ { eqs = yyleng - 2; iscomment = 1; BEGIN(LONG); }
<COMMENT>[^\[\r\n][^\r\n]* { BEGIN(INITIAL); }
<COMMENT>[\r\n] { BEGIN(INITIAL); }
<COMMENT>"[" ;
\[=*\[ { eqs = yyleng - 2; iscomment = 0; BEGIN(LONG); }
<LONG>\]=*\] { if (yyleng == eqs + 2) { BEGIN(INITIAL); if (!iscomment) return STR; } else yyless(yyleng - 1); }
<LONG><<EOF>> { return BAD; }
<LONG>(.|\n) ;
\"([^\"\\\r\n]|\\(.|\n))*\" { return STR; }
\'([^\'\\\r\n]|\\(.|\n))*\' { return STR; }
0[xX][0-9a-fA-F]+ { return NUMBER; }
([0-9]+(\.[0-9]*)?|\.[0-9]+)([eE][+-]?[0-9]+)? { return NUMBER; }
"and"       { return AND; }
"break"     { return BREAK; }
"do"        { return DO; }
"else"      { return ELSE; }
"elseif"    { return ELSEIF; }
"end"       { return END; }
"false"     { return FALSE; }
"for"       { return FOR; }
"function"  { return FUNCTION; }
"if"        { return IF; }
"in"        { return IN; }
"local"     { return LOCAL; }
"nil"       { return NIL; }
"not"       { return NOT; }
"or"        { return OR; }
"repeat"    { return REPEAT; }
"return"    { return RETURN; }
"then"      { return THEN; }
"true"      { return TRUE; }
"until"     { return UNTIL; }
"while"     { return WHILE; }
[a-zA-Z_][a-zA-Z_0-9]* { return NAME; }
"..." { return DOTS; }
".."  { return CONCAT; }
"=="  { return EQ; }
"~="  { return NE; }
"<="  { return LE; }
">="  { return GE; }
. { return yytext[0]; }
%%
