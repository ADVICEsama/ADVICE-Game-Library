#pragma once
#include <QCollator>
#include <QList>
#include <algorithm>

// Direct comparison preserves numeric runs on Windows where Qt's binary sort
// keys can order 100 before 2. Both clients cache ranks, not the keys.
template<class Rows>
QList<int> catalogNameRanks(const Rows &games){
    QCollator cmp{QLocale(QLocale::Chinese)};
    cmp.setNumericMode(true);
    cmp.setCaseSensitivity(Qt::CaseInsensitive);
    QList<int> order;
    order.reserve(games.size());
    for(int i=0;i<games.size();++i)order.append(i);
    std::stable_sort(order.begin(),order.end(),[&](int a,int b){
        return cmp.compare(games.at(a).name,games.at(b).name)<0;
    });
    QList<int> ranks(games.size());
    int rank=0;
    for(int i:std::as_const(order))ranks[i]=rank++;
    return ranks;
}
