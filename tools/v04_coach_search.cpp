// Offline candidate generator, never part of the game or a source of outcomes.
// Every proposed suffix must be replayed by v04_coach_import_proofs.gd against
// production ChessRules and OpponentPolicy before it can enter a proof resource.
// Input contains positions and legal policy mappings only, no sample identities.
// This fast model handles ticket-free positions; ticket games use the live solver.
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
const int V[8]={0,100,315,335,510,950,0,510};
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
string uci(Move m){return coord(m.f)+coord(m.t)+(m.p?string(1,".pnbrqkc"[m.p]):"")+(m.kind?"c":"");}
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
 if(m.kind){moving=side*7;if(side==1)t.wr--;else t.br--;}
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
vector<Move> pseudo(const State&s,int f,bool cannon=false){
 vector<Move>v;int side=sign(s.c[f]),k=cannon?7:abs(s.c[f]),x=f%8,y=f/8;
 if(k==1){int next=f+side*8;if(next>=0&&next<64&&s.c[next]==0){pawnadd(v,f,next);if(y==(side==1?1:6)&&s.c[f+side*16]==0)add(v,f,f+side*16);}
  for(int d:{-1,1})if(inside(x+d,y+side)){int t=next+d;if(s.c[t]*side<0&&abs(s.c[t])!=6)pawnadd(v,f,t);else if(t==s.ep&&s.c[t]==0&&s.c[t-side*8]==-side)pawnadd(v,f,t,true);}
 }else if(k==2||k==6){
  for(auto &d:(k==2?DN:DS)){int t=f+d[0]+8*d[1];if(inside(x+d[0],y+d[1])&&s.c[t]*side<=0&&abs(s.c[t])!=6)add(v,f,t);}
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
 if(cannon)for(auto&m:v)m.kind=1;return v;
}
vector<Move> legal(const State&s){
 vector<Move>v;for(int f=0;f<64;f++)if(s.c[f]*s.turn>0){
  auto p=pseudo(s,f);if(abs(s.c[f])==4&&(s.turn==1?s.wr:s.br)>0){auto q=pseudo(s,f,true);p.insert(p.end(),q.begin(),q.end());}
  for(auto m:p)if(!checked(apply(s,m),s.turn))v.push_back(m);
 }return v;
}
bool insufficient(const State&s){
 int men=0,minors=0,color=-1;bool cannon=false,knight=false,mixed=false;
 for(int f=0;f<64;f++){int p=abs(s.c[f]);if(p==0||p==6)continue;men++;cannon|=p==7;if(p!=2&&p!=3)minors-=100;else minors++;
  if(p==2)knight=true;if(p==3){int c=(f%8+f/8)%2;if(color>=0&&c!=color)mixed=true;color=c;}}
 if(men==1&&cannon)return true;if(minors!=men)return false;return minors<=1||(!knight&&!mixed);
}
int outcome(const State&s,const vector<Move>&m){
 if(m.empty())return checked(s,s.turn)?-s.turn:2;
 if(insufficient(s)||s.half>=150||visits(s,key(s))>=5)return 2;return 0;
}
int outcome(const State&s){return outcome(s,legal(s));}
int evaluate(const State&s,bool check){
 int score=0,material=0;
 for(int i=0;i<64;i++){int p=s.c[i],k=abs(p);if(p==0||k==6)continue;material+=V[k];
  int center=7-abs(2*(i%8)-7)-abs(2*(i/8)-7),pos=center*3;
  if(k==1)pos+=(p>0?i/8:7-i/8)*13;score+=sign(p)*(V[k]+pos);
 }
 int wk=king(s,1),bk=king(s,-1);
 if(material<2200){int d=max(abs(wk%8-bk%8),abs(wk/8-bk/8)),weak=score>0?bk:wk;
  int edge=max(abs(2*(weak%8)-7),abs(2*(weak/8)-7));score+=sign(score)*((7-d)*10+edge*8);}
 return score*s.turn-(check?35:0);
}
int leaf(const State&s,int ply){
 bool check=checked(s,s.turn);
 if(!check){
  if(s.half>=150||(s.half==0&&insufficient(s))||visits(s,key(s))>=5)return 0;
  int k=king(s,s.turn);
  for(auto&d:DS){int f=k%8+d[0],r=k/8+d[1];if(inside(f,r)&&s.c[f+r*8]==0&&!attacked(s,f+r*8,-s.turn))return evaluate(s,false);}
 }
 auto m=legal(s);int o=outcome(s,m);
 if(o)return o==2?0:-100000+ply;return evaluate(s,check);
}
int teaching(const State&s,Move m){
 State t=apply(s,m);int k=abs(s.c[m.f]),score=s.c[m.t]==0?60:0;
 if(!checked(t,-s.turn))score+=30;
 if(k==7){int q=king(s,-s.turn);score+=(m.t%8==q%8||m.t/8==q/8)?40:20;}else if(k==3)score+=15;return score;
}
unordered_map<uint64_t,string> white_graph;
unordered_map<uint64_t,vector<vector<string>>> black_graph;
unordered_map<uint64_t,Move> white_cache;
Move choose(const State&s){
 // The established KRK lesson uses the original novice tie-break and
 // the exact rook table. Leave these continuations to the live solver.
 if(count(s.c.begin(),s.c.end(),0)==61 && count(s.c.begin(),s.c.end(),-4)==1)return {};
 uint64_t ck=complete_key(s);auto cached=white_cache.find(ck);if(cached!=white_cache.end())return cached->second;
 auto moves=legal(s);if(outcome(s,moves))return {};
 auto known=white_graph.find(key(s));if(known!=white_graph.end())for(auto m:moves)if(uci(m)==known->second){white_cache[ck]=m;return m;}
 struct Rank{Move m;int score,visits;};vector<Rank>rank;
 int floor=-100001;
 for(auto m:moves){State t=apply(s,m,true);auto replies=legal(t);int o=outcome(t,replies),score;
  if(o)score=o==2?0:99999;
  else{int best=-100001;for(auto r:replies){
    best=max(best,-leaf(apply(t,r,true),2));
    // Even before a possible repetition penalty this move is below
    // the inclusive novice preference band. It cannot be selected.
    if(-best<floor-140)break;
   }score=-best;}
  int n=visits(s,key(t));if(n>0&&score!=0&&abs(score)<99900)score-=min(n,2)*32;
  if(score>=floor-140)rank.push_back({m,score,n});
  floor=max(floor,score);
 }
 sort(rank.begin(),rank.end(),[](auto a,auto b){return a.score==b.score?uci(a.m)<uci(b.m):a.score>b.score;});
 auto best=rank.front();Move answer=best.m;
 if(best.score<99900&&best.visits==0){vector<Move>c;
  for(auto e:rank)if(!(e.visits>0&&e.score<best.score)&&e.score>=best.score-140&&e.score>-99900)c.push_back(e.m);
  sort(c.begin(),c.end(),[&s](auto a,auto b){int x=teaching(s,a),y=teaching(s,b);return x==y?uci(a)<uci(b):x>y;});if(!c.empty())answer=c.front();
 }
 white_cache[ck]=answer;return answer;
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
State read_state(istream&in){State s;for(int&i:s.c)in>>i;in>>s.turn>>s.rights>>s.ep>>s.wr>>s.br>>s.half>>s.full;return s;}
int main(int argc,char**argv){
 if(argc<3){cerr<<"Usage: search input output [milliseconds] [beam width]\n";return 1;}
 ifstream in(argv[1]);ofstream out(argv[2]);int n;in>>n;
 for(int i=0;i<n;i++){State s=read_state(in);string code;in>>code;white_graph[key(s)]=code;}
 in>>n;for(int i=0;i<n;i++){State s=read_state(in);int len;in>>len;vector<string>line(len);for(auto&x:line)in>>x;black_graph[key(s)].push_back(line);}
 in>>n;int budget=argc>3?stoi(argv[3]):4000,width=argc>4?stoi(argv[4]):48;
 for(int i=0;i<n;i++){State s=read_state(in);int nr;in>>nr;for(int j=0;j<nr;j++){State old=read_state(in);int count;in>>count;for(int c=0;c<count;c++)s.visits.push_back(key(old));}
  auto start=Clock::now();auto line=solve(s,budget,width);out<<i;for(auto&code:line)out<<' '<<code;out<<'\n';out.flush();
  cout<<"case "<<i<<" decisions "<<(line.size()+1)/2<<" ms "<<chrono::duration_cast<chrono::milliseconds>(Clock::now()-start).count()<<" cache "<<white_cache.size()<<endl;
  if(white_cache.size()>500000)white_cache.clear();
 }
}
