#pragma once
#include <stdio.h>
#include <string.h>
#include <stdlib.h>
#define PROP_VALUE_MAX 92
/* Host shim: reads key=value lines from $FAKE_PROPS. */
static inline int __system_property_get(const char *k, char *v){
  const char *p=getenv("FAKE_PROPS"); char line[256]; v[0]=0; if(!p) return 0;
  FILE*f=fopen(p,"r"); if(!f) return 0; size_t n=strlen(k);
  while(fgets(line,sizeof line,f)){ if(!strncmp(line,k,n)&&line[n]=='='){ line[strcspn(line,"\n")]=0; snprintf(v,PROP_VALUE_MAX,"%s",line+n+1); break;} }
  fclose(f); return (int)strlen(v);}
static inline int __system_property_set(const char*k,const char*v){(void)k;(void)v;return 0;}
