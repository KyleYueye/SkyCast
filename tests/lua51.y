/* Static syntax check for Lua 5.1. No code generation or evaluation. */
%{
#include <stdio.h>
int yylex(void);
extern int yylineno;
void yyerror(const char *why);
%}
/* The next '(' can be either the continuation of a call or a new statement. */
%glr-parser
%expect 1
%expect-rr 1
%token NAME NUMBER STR BAD
%token AND BREAK DO ELSE ELSEIF END FALSE FOR FUNCTION IF IN LOCAL NIL NOT OR REPEAT RETURN THEN TRUE UNTIL WHILE
%token DOTS CONCAT LE GE EQ NE
%left OR
%left AND
%left '<' '>' LE GE EQ NE
%right CONCAT
%left '+' '-'
%left '*' '/' '%'
%right NOT NEG '#'
%right '^'
%error-verbose
%%
block : stats | stats RETURN optlist semi | stats BREAK semi ;
stats : | stats stat semi ;
semi : | ';' ;
stat : vars '=' explist
     | call
     | DO block END
     | WHILE exp DO block END
     | REPEAT block UNTIL exp
     | IF exp THEN block elif els END
     | FOR NAME '=' exp ',' exp step DO block END
     | FOR names IN explist DO block END
     | FUNCTION funcname body
     | LOCAL FUNCTION NAME body
     | LOCAL names
     | LOCAL names '=' explist ;
step : | ',' exp ;
elif : | elif ELSEIF exp THEN block ;
els : | ELSE block ;
funcname : path | path ':' NAME ;
path : NAME | path '.' NAME ;
vars : var | vars ',' var ;
var : NAME | prefix '[' exp ']' | prefix '.' NAME ;
names : NAME | names ',' NAME ;
optlist : | explist ;
explist : exp | explist ',' exp ;
prefix : var | call | '(' exp ')' ;
call : prefix args | prefix ':' NAME args ;
args : '(' optlist ')' | obj | STR ;
body : '(' params ')' block END ;
params : | names | names ',' DOTS | DOTS ;
obj : '{' '}' | '{' fields '}' | '{' fields delim '}' ;
fields : field | fields delim field ;
field : '[' exp ']' '=' exp | NAME '=' exp | exp ;
delim : ',' | ';' ;
exp : NIL | FALSE | TRUE | NUMBER | STR | DOTS | FUNCTION body | prefix | obj
    | exp AND exp | exp OR exp
    | exp LE exp | exp GE exp | exp NE exp | exp EQ exp | exp '<' exp | exp '>' exp
    | exp CONCAT exp | exp '+' exp | exp '-' exp
    | exp '*' exp | exp '/' exp | exp '%' exp | exp '^' exp
    | '-' exp %prec NEG | NOT exp | '#' exp ;
%%
void yyerror(const char *why) { fprintf(stderr, "line %d: %s\n", yylineno, why); }
int main(void) { return yyparse(); }
