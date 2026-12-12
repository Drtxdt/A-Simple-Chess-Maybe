// Ticket-free court search used only offline. Adapted from the independent
// v04_coach_search.cpp. Every line is verified in Godot before use. The
// inputs contain chess states and budgets, never evaluation lists or IDs.
#include <algorithm>
#include <array>
#include <chrono>
#include <cmath>
#include <cstdint>
#include <fstream>
#include <iostream>
#include <sstream>
#include <string>
#include <unordered_map>
#include <unordered_set>
#include <vector>
using namespace std;
using Clock=chrono::steady_clock;
const int V[9]={0,100,315,335,510,950,0,510,285};
const int DS[8][2]={{1,0},{-1,0},{0,1},{0,-1},{1,1},{1,-1},{-1,1},{-1,-1}};
const int DN[8][2]={{1,2},{2,1},{-1,2},{-2,1},{1,-2},{2,-1},{-1,-2},{-2,-1}};
struct Move { int f=-1,t=-1,p=0,kind=0,castle=-1; bool ep=false; };
struct State {
 array<int,64> c{}; int turn=-1,rights=0,ep=-1,wr=0,br=0,half=0,full=1;
 vector<uint64_t> visits;
};
int sign(int x){return (x>0)-(x<0);}
bool inside(int f,int r){return f>=0&&f<8&&r>=0&&r<8;}
string coord(int s){return string(1,char('a'+s%8))+char('1'+s/8);}
string uci(Move m){return coord(m.f)+coord(m.t)+(m.p?string(1,".pnbrqkc"[m.p]):"")+(m.kind==1?"c":(m.kind==2?"h":""));}
uint64_t key(const State&s){
 uint64_t h=1469598103934665603ULL;
 for(int p:s.c){h^=p+8;h*=1099511628211ULL;}
 for(int p:{s.turn,s.rights,s.ep,s.wr,s.br}){h^=uint64_t(p+16);h*=1099511628211ULL;}
 return h;
}
uint64_t complete_key(const State&s){
 uint64_t h=key(s)^((uint64_t)s.half<<32);
 for(auto p:s.visits)h=(h^p)*1099511628211ULL;
 return h;
}
int visits(const State&s,uint64_t k){return count(s.visits.begin(),s.visits.end(),k);}
bool attacks(const State&s,int f,int t){
 if(f==t)return false;
 int p=s.c[f],k=abs(p),dx=t%8-f%8,dy=t/8-f/8;
 if(k==1)return abs(dx)==1&&dy==sign(p);
 if(k==2)return abs(dx)*abs(dy)==2;
 if(k==8)return abs(dx)*abs(dy)==2&&!s.c[f+(abs(dx)==2?sign(dx):8*sign(dy))];
 if(k==6)return max(abs(dx),abs(dy))==1;
 bool straight=dx==0||dy==0,diagonal=abs(dx)==abs(dy);
 if(!(((k==4||k==5||k==7)&&straight)||((k==3||k==5)&&diagonal)))return false;
 int step=sign(dx)+8*sign(dy),n=0;
 for(int q=f+step;q!=t;q+=step)n+=s.c[q]!=0;
 return n==(k==7?1:0);
}
bool attacked(const State&s,int t,int side){for(int f=0;f<64;f++)if(s.c[f]*side>0&&attacks(s,f,t))return true;return false;}
int king(const State&s,int side){for(int f=0;f<64;f++)if(s.c[f]==side*6)return f;return -1;}
bool checked(const State&s,int side){int k=king(s,side);return k<0||attacked(s,k,-side);}
State apply(const State&s,Move m,bool record=false){
 State t=s;int moving=s.c[m.f],side=sign(moving),captured=s.c[m.t];
 t.c[m.f]=0;
 if(m.kind){moving=side*(6+m.kind);if(side==1)t.wr--;else t.br--;}
 if(m.ep){captured=t.c[m.t-side*8];t.c[m.t-side*8]=0;}
 t.c[m.t]=m.p?side*m.p:moving;
 if(m.castle>=0){t.c[m.castle]=0;t.c[(m.f+m.t)/2]=side*4;}
 if(abs(s.c[m.f])==6)t.rights&=~(side==1?3:12);
 static const pair<int,int> corners[]={{7,1},{0,2},{63,4},{56,8}};
 if(t.rights)for(auto b:corners)if(m.f==b.first||m.t==b.first)t.rights&=~b.second;
 t.ep=abs(s.c[m.f])==1&&abs(m.f-m.t)==16?(m.f+m.t)/2:-1;
 t.half=captured||abs(moving)==1||m.kind?0:s.half+1;t.full+=side==-1;t.turn=-side;
 if(record)t.visits.push_back(key(t));return t;
}
void add(vector<Move>&v,int f,int t,int k=0,int p=0,bool ep=false,int castle=-1){v.push_back({f,t,p,k,castle,ep});}
void pawnadd(vector<Move>&v,int f,int t,bool ep=false){if(t/8==0||t/8==7)for(int p:{5,4,3,2})add(v,f,t,0,p,ep);else add(v,f,t,0,0,ep);}
vector<Move> pseudo(const State&s,int f,int box=0){
 vector<Move>v;int side=sign(s.c[f]),k=box?6+box:abs(s.c[f]),x=f%8,y=f/8;
 if(k==1){int next=f+side*8;if(next>=0&&next<64&&s.c[next]==0){pawnadd(v,f,next);if(y==(side==1?1:6)&&s.c[f+side*16]==0)add(v,f,f+side*16);}
  for(int d:{-1,1})if(inside(x+d,y+side)){int t=next+d;if(s.c[t]*side<0&&abs(s.c[t])!=6)pawnadd(v,f,t);else if(t==s.ep&&s.c[t]==0&&s.c[t-side*8]==-side)pawnadd(v,f,t,true);}
 }else if(k==2||k==6||k==8){
  for(auto &d:(k==6?DS:DN)){int t=f+d[0]+8*d[1];if(inside(x+d[0],y+d[1])&&s.c[t]*side<=0&&abs(s.c[t])!=6&&!(k==8&&s.c[f+(abs(d[0])==2?sign(d[0]):8*sign(d[1]))]))add(v,f,t);}
  int base=side==1?0:56;
  if(k==6&&f==base+4&&!checked(s,side))for(int wing=0;wing<2;wing++){
   if(!(s.rights&(1<<(wing+(side==1?0:2)))))continue;int r=base+(wing==0?7:0);if(s.c[r]!=side*4)continue;
   bool clear=true;for(int z:(wing==0?vector<int>{5,6}:vector<int>{1,2,3}))if(s.c[base+z])clear=false;
   int step=wing==0?1:-1;State crossing=s;crossing.c[f]=0;crossing.c[f+step]=side*6;
   if(clear&&!checked(crossing,side))add(v,f,f+step*2,0,0,false,r);
  }
 }else{
  for(int di=0;di<8;di++){
   if(di<4&&!(k==4||k==5||k==7))continue;if(di>=4&&!(k==3||k==5))continue;
   int dx=DS[di][0],dy=DS[di][1],a=x+dx,b=y+dy,n=0;
   while(inside(a,b)){int t=a+b*8,p=s.c[t];
    if(k==7){if(n==0){if(p==0)add(v,f,t);else n=1;}else if(p){if(p*side<0&&abs(p)!=6)add(v,f,t);break;}}
    else{if(p*side<=0&&abs(p)!=6)add(v,f,t);if(p)break;}a+=dx;b+=dy;
   }
  }
 }
 if(box)for(auto&m:v)m.kind=box;return v;
}

vector<Move> raw(const State&s,bool with_box,bool only_box=false){
 vector<Move>v;
 for(int f=0;f<64;f++)if(s.c[f]*s.turn>0){
  if(!only_box)for(auto m:pseudo(s,f))if(!checked(apply(s,m),s.turn))v.push_back(m);
  int piece=abs(s.c[f]);
  if(with_box&&(s.turn==1?s.wr:s.br)&&(piece==4||piece==3))
   for(auto m:pseudo(s,f,piece==4?1:2))if(!checked(apply(s,m),s.turn))v.push_back(m);
 }
 return v;
}
bool black_mate(const State&s){
 for(auto m:raw(s,true)){State t=apply(s,m);if(checked(t,1)&&raw(t,true).empty())return true;}
 return false;
}
bool insufficient(const State&s);
vector<Move> legal(const State&s){
 if(s.turn==-1)return raw(s,true);
 auto ordinary=raw(s,false);
 if(!s.wr||!checked(s,1))return ordinary;
 auto swaps=raw(s,true,true);if(swaps.empty())return ordinary;
 for(auto m:ordinary){
  auto after=apply(s,m,true);
  if(s.half>=100||visits(s,key(s))>=3||after.half>=100||visits(after,key(after))>=3||insufficient(after)||!black_mate(after))return ordinary;
 }
 ordinary.insert(ordinary.end(),swaps.begin(),swaps.end());return ordinary;
}
bool insufficient(const State&s){
 int men=0,minors=0,color=-1;bool cannon=false,knight=false,mixed=false;
 for(int f=0;f<64;f++){int p=abs(s.c[f]);if(p==0||p==6)continue;men++;cannon|=p==7;if(p!=2&&p!=3&&p!=8)minors-=100;else minors++;
  if(p==2||p==8)knight=true;if(p==3){int c=(f%8+f/8)%2;if(color>=0&&c!=color)mixed=true;color=c;}}
 if(men==1&&cannon)return true;if(minors!=men)return false;return minors<=1||(!knight&&!mixed&&!(s.br&&count(s.c.begin(),s.c.end(),-3))&&!(s.wr&&count(s.c.begin(),s.c.end(),3)));
}
int outcome(const State&s,const vector<Move>&m){
 if(m.empty())return checked(s,s.turn)?-s.turn:2;
 if(insufficient(s)||s.half>=150||visits(s,key(s))>=5)return 2;return 0;
}
int outcome(const State&s){return outcome(s,legal(s));}

unordered_map<uint64_t,vector<vector<string>>> black_graph;
unordered_map<uint64_t,Move> white_cache;
Move choose(const State&s){
 uint64_t ck=complete_key(s);auto cached=white_cache.find(ck);if(cached!=white_cache.end())return cached->second;
 auto moves=legal(s);if(outcome(s,moves))return {};
 bool guard=s.wr&&count(s.c.begin(),s.c.end(),3)&&none_of(s.c.begin(),s.c.end(),[](int p){return p>0&&p!=3&&p!=6;});
 vector<pair<int,Move>> ranked;
 int king_black=king(s,-1);
 for(auto m:moves){
  auto t=apply(s,m,true);bool checking=checked(t,-1);
  if(checking&&raw(t,true).empty())return white_cache[ck]=m;
  int piece=abs(t.c[m.t]),score=V[abs(s.c[m.t])]*8;
  if(m.ep)score+=800;
  if(m.p)score+=V[piece]*8;
  if(checking)score+=2700;
  if(m.kind)score+=180;
  if(guard&&piece==6)score+=4800;
  if(piece!=6&&attacked(t,m.t,-1))score-=V[piece]*(attacked(t,m.t,1)?2:6);
  int dx=abs(m.t%8-king_black%8),dy=abs(m.t/8-king_black/8);
  if(piece==7&&(dx==0||dy==0))score+=4350;
  if(piece!=6)score+=(7-max(dx,dy))*12;
  score+=(14-abs(2*(m.t%8)-7)-abs(2*(m.t/8)-7))*9;
  score-=500*visits(s,key(t));ranked.push_back({score,m});
 }
 sort(ranked.begin(),ranked.end(),[](auto a,auto b){return a.first==b.first?uci(a.second)<uci(b.second):a.first>b.first;});
 for(auto item:ranked){auto t=apply(s,item.second,true);
  if(outcome(t)||!black_mate(t))return white_cache[ck]=item.second;
 }
 return white_cache[ck]=ranked[0].second;
}
vector<string> mapped(State s,int remaining){
 auto found=black_graph.find(key(s));if(found==black_graph.end())return {};
 for(auto&line:found->second){if(int((line.size()+1)/2)>remaining)continue;State b=s;bool ok=true;
  for(auto&code:line){auto moves=legal(b);if(outcome(b,moves)){ok=false;break;}Move selected;for(auto m:moves)if(uci(m)==code)selected=m;
   if(selected.f<0||(b.turn==1&&uci(choose(b))!=code)){ok=false;break;}b=apply(b,selected,true);}
  if(ok&&outcome(b)==-1)return line;
 }return {};
}
int shape(const State&s){
 int score=0,wk=king(s,1),bk=king(s,-1),controlled=0;
 for(int i=0;i<64;i++){int p=s.c[i],k=abs(p);if(!p||k==6)continue;score-=sign(p)*V[k];
  if(p<0){int d=max(abs(i%8-wk%8),abs(i/8-wk/8));score+=(7-d)*5;if(attacked(s,i,1))score-=V[k]/5;}}
 for(auto&d:DS){int f=wk%8+d[0],r=wk/8+d[1];if(!inside(f,r)||s.c[f+r*8]>0||attacked(s,f+r*8,-1))controlled++;}
 score+=controlled*35+(7-max(abs(wk%8-bk%8),abs(wk/8-bk/8)))*8-visits(s,key(s))*40;
 return score;
}
struct Node{State s;vector<string>line;int score=0;};
vector<string> solve(State initial,int budget,int width){
 auto deadline=Clock::now()+chrono::milliseconds(budget);
 if(none_of(initial.c.begin(),initial.c.end(),[](int p){return p<0&&p!=-6;}))return {};
 // Enumerate every real two-black-decision witness before longer book lines.
 auto first=legal(initial);
 for(auto m:first){State end=apply(initial,m,true);if(checked(end,1)&&outcome(end)==-1)return {uci(m)};}
 for(auto m:first){State after=apply(initial,m,true);if(outcome(after))continue;Move r=choose(after);if(r.f<0)continue;
  State next=apply(after,r,true);if(outcome(next))continue;
  for(auto last:legal(next)){State end=apply(next,last,true);if(checked(end,1)&&outcome(end)==-1)return {uci(m),uci(r),uci(last)};}
 }
 vector<Node>front={{initial,{}}};unordered_set<uint64_t>seen;seen.insert(key(initial));
 for(int depth=0;depth<10;depth++){
  vector<Node>next;
  for(auto &node:front){
   if(Clock::now()>=deadline)return {};
   auto known=mapped(node.s,10-depth);if(!known.empty()){auto line=node.line;line.insert(line.end(),known.begin(),known.end());return line;}
   struct Candidate{Move m;State s;int score;};vector<Candidate> candidates;
   for(auto m:legal(node.s)){State t=apply(node.s,m,true);int o=outcome(t);if(o==-1){auto line=node.line;line.push_back(uci(m));return line;}if(o)continue;
    candidates.push_back({m,t,shape(t)+(checked(t,1)?90:0)});}
   sort(candidates.begin(),candidates.end(),[](auto&a,auto&b){return a.score==b.score?uci(a.m)<uci(b.m):a.score>b.score;});
   // Full branching is cheap offline. The beam only prunes subsequent boards,
   // including quiet king approaches, sacrifices, captures and rook conversions.
   for(auto &candidate:candidates){
    if(Clock::now()>=deadline)return {};
    Move r=choose(candidate.s);if(r.f<0)continue;State t=apply(candidate.s,r,true);if(outcome(t))continue;
    if(!seen.insert(key(t)).second)continue;
    auto line=node.line;line.push_back(uci(candidate.m));line.push_back(uci(r));
    if(depth+1>=10)continue;
    for(auto m:legal(t)){State end=apply(t,m,true);if(checked(end,1)&&outcome(end)==-1){line.push_back(uci(m));return line;}}
    auto known=mapped(t,9-depth);if(!known.empty()){line.insert(line.end(),known.begin(),known.end());return line;}
    next.push_back({t,line,shape(t)});
   }
  }
  if(next.empty())return {};
  sort(next.begin(),next.end(),[](auto&a,auto&b){return a.score==b.score?a.line<b.line:a.score>b.score;});
  if((int)next.size()>width)next.resize(width);front=move(next);
 }
 return {};
}

State opening(){
 State s;
 s.c[49]=4;s.c[53]=-2;s.c[43]=-3;s.c[44]=3;s.c[39]=6;s.c[28]=-5;s.c[8]=-4;s.c[15]=-6;
 s.wr=1;s.visits.push_back(key(s));return s;
}
bool step(State&s,string code){
 for(auto m:legal(s))if(uci(m)==code){s=apply(s,m,true);return true;}return false;
}
string join(const vector<string>&line){
 string result;
 for(auto &c:line){if(!result.empty())result+=" ";result+=c;}
 return result;
}
void save_line(State s,vector<string>line){
 for(int i=0;i<int(line.size());i++){
  if(s.turn==-1){
   vector<string>suffix(line.begin()+i,line.end());
   auto &group=black_graph[key(s)];
   if(find(group.begin(),group.end(),suffix)==group.end())group.push_back(suffix);
  }
  if(!step(s,line[i]))return;
 }
}
void expand(State s,string prefix,int depth,vector<pair<string,State>>&jobs){
 if(depth<=0)return;
 for(auto m:legal(s)){
  auto t=apply(s,m,true);auto line=prefix.empty()?uci(m):prefix+" "+uci(m);
  if(outcome(t))continue;
  auto r=choose(t);if(r.f<0)continue;
  auto b=apply(t,r,true);line+=" "+uci(r);
  if(outcome(b))continue;
  jobs.push_back({line,b});
  expand(b,line,depth-1,jobs);
 }
}
int main(int argc,char**argv){
 if(argc<6){cerr<<"usage: native roots.txt results.txt budget width depth [shard shards] [warmup.txt]"<<endl;return 2;}
 ifstream roots(argv[1]);ofstream out(argv[2]);int budget=stoi(argv[3]),width=stoi(argv[4]),depth=stoi(argv[5]);
 int shard=argc>6?stoi(argv[6]):0,shards=argc>7?stoi(argv[7]):1;
 if(argc>8){
  ifstream base(argv[8]);string full;
  while(getline(base,full)){if(full.empty())continue;istringstream tokens(full);string code;vector<string>line;while(tokens>>code)line.push_back(code);save_line(opening(),line);}
 }
 vector<pair<string,State>>jobs;
 string prefix;
 while(getline(roots,prefix)){
  State s=opening();istringstream sequence(prefix);string code;
  while(sequence>>code){
   if(!step(s,code)){cerr<<"invalid path "<<prefix<<" "<<code<<endl;return 3;}
  }
  if(s.turn==1){auto reply=choose(s);if(reply.f<0)continue;s=apply(s,reply,true);prefix+=" "+uci(reply);}
  if(outcome(s))continue;
  jobs.push_back({prefix,s});expand(s,prefix,depth,jobs);
 }
 unordered_set<uint64_t>known;int current=0,solved=0;
 for(auto &entry:jobs){
  auto&s=entry.second;
  if(!known.insert(key(s)).second||((int(known.size())-1)%shards)!=shard)continue;
  current++;
  auto start=Clock::now();
  auto line=solve(s,budget,width);
  auto ms=chrono::duration_cast<chrono::milliseconds>(Clock::now()-start).count();
  out<<entry.first<<"|"<<join(line)<<"|"<<ms<<"\n";out.flush();
  if(!line.empty()){solved++;save_line(s,line);}
  if(current%50==0)cout<<"jobs "<<current<<" solved "<<solved<<" cache "<<white_cache.size()<<endl;
  if(white_cache.size()>140000)white_cache.clear();
 }
 cout<<"paths "<<jobs.size()<<" positions "<<known.size()<<" jobs "<<current<<" solved "<<solved<<endl;
}
