// toy_lib.h - a tiny library for the runner self-test (C++ side).
//
// Accumulators by name. Ops: new <o>; add <o> <v> [@t]; get <o> (returns
// the sum); boom <o> <n> (reports n errors). Stats: sum, count, last_t,
// mean (missing while count is 0). The SV twin is tests/toy/toy_top.sv.
#pragma once
#include <map>

#include "dv_vec.h"

// The toy library on a plain counter time base (no SystemC).
class toy_lib : public dv_vec::lib {
 public:
  struct acc {
    int64_t sum = 0, count = 0, last_t = 0;
  };
  std::map<std::string, acc> objs;
  int64_t t_now = 0;

  bool op(const dv_vec::line& l, double& ret, bool& has_ret) override {
    const std::string& o = l.op();
    const std::string& n = l.arg(1);
    if (o == "new") {
      if (objs.count(n)) error("object " + n + " exists");
      else objs[n] = acc();
      return true;
    }
    if (o == "boom") {
      for (int64_t i = 0; i < l.i64(2); i++) error("boom");
      return true;
    }
    if (o != "add" && o != "get") return false;
    auto it = objs.find(n);
    if (it == objs.end()) {
      error("no object " + n);
      return true;
    }
    if (o == "add") {
      it->second.sum += l.i64(2);
      it->second.count++;
      it->second.last_t = l.at >= 0 ? l.at : now();
    } else {
      ret = (double)it->second.sum;
      has_ret = true;
    }
    return true;
  }
  bool stat(const std::string& obj, const std::string& st, double& v) override {
    auto it = objs.find(obj);
    if (it == objs.end()) return false;
    const acc& a = it->second;
    if (st == "sum") v = (double)a.sum;
    else if (st == "count") v = (double)a.count;
    else if (st == "last_t") v = (double)a.last_t;
    else if (st == "mean" && a.count) v = (double)a.sum / (double)a.count;
    else return false;
    return true;
  }
  std::string kind(const std::string& obj) override { return objs.count(obj) ? "acc" : "-"; }
  int64_t now() override { return t_now; }
  void advance_to(int64_t t) override { t_now = t; }
};
